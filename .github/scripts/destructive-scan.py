#!/usr/bin/env python3
"""Statement-aware scan for destructive migrations (D-72, D-77; PR #122 finding F4).

usage: destructive-scan.py FILE...
exit:  0 nothing found, 1 findings printed (one per line: file:line: reason: statement), 2 the scan
       itself failed (unreadable file, unterminated comment or string). A failed scan is never "clean".

The file is split into statements the way PostgreSQL reads it: -- and nested /* */ comments are
dropped, quoted strings and dollar-quoted bodies are skipped when looking for a ';', whitespace is
collapsed. Every statement is then matched as a whole, so a statement split over several lines is
found like a one-line one. Line numbers are those of the original file.

String literals and function bodies are blanked before matching: they are data or a stored
definition, not something the migration executes. A DO block does run, so its body (and its
string literals, for EXECUTE '...') is scanned.

Flagged: drop (any object, also ALTER TABLE ... DROP ...), truncate, delete from, ALTER [COLUMN] c
[SET DATA] TYPE, disable row level security, no force row level security.

Not flagged: DROP POLICY/TRIGGER/FUNCTION IF EXISTS (no CASCADE) that the same migration re-creates
later in the file (the idempotent redefinition pattern). A drop without that re-create, or with
CASCADE, stays blocked.
"""
import re
import sys


class ScanError(Exception):
    pass


DOLLAR = re.compile(r'\$([A-Za-z_][A-Za-z0-9_]*)?\$')
WORD = re.compile(r'[A-Za-z0-9_]')


def split_statements(text, line0=1):
    """Return [{'line', 'raw', 'blank', 'bodies'}]: raw keeps string literals, blank blanks them."""
    stmts = []
    st = {'raw': [], 'blank': [], 'bodies': [], 'line': None}
    line = line0
    i, n = 0, len(text)

    def emit(raw, blank=None):
        if st['line'] is None and raw.strip():
            st['line'] = line
        st['raw'].append(raw)
        st['blank'].append(raw if blank is None else blank)

    def flush():
        blank = ''.join(st['blank'])
        if blank.strip():
            stmts.append({'line': st['line'] or line0, 'raw': ''.join(st['raw']),
                          'blank': blank, 'bodies': st['bodies']})
        st.update(raw=[], blank=[], bodies=[], line=None)

    while i < n:
        c = text[i]
        if text.startswith('--', i):
            j = text.find('\n', i)
            i = n if j < 0 else j
            emit(' ')
            continue
        if text.startswith('/*', i):
            depth, j = 1, i + 2
            while j < n and depth:
                if text.startswith('/*', j):
                    depth, j = depth + 1, j + 2
                elif text.startswith('*/', j):
                    depth, j = depth - 1, j + 2
                else:
                    j += 1
            if depth:
                raise ScanError('unterminated /* comment')
            emit(' ')
            line += text.count('\n', i, j)
            i = j
            continue
        if c == "'":
            # E'...' strings take backslash escapes.
            esc = i > 0 and text[i - 1] in 'eE' and (i < 2 or not WORD.match(text[i - 2]))
            j = i + 1
            while True:
                if j >= n:
                    raise ScanError('unterminated string literal')
                if esc and text[j] == '\\':
                    j += 2
                elif text.startswith("''", j):
                    j += 2
                elif text[j] == "'":
                    j += 1
                    break
                else:
                    j += 1
            emit(text[i:j], "''")
            line += text.count('\n', i, j)
            i = j
            continue
        if c == '"':
            j = i + 1
            while True:
                if j >= n:
                    raise ScanError('unterminated quoted identifier')
                if text.startswith('""', j):
                    j += 2
                elif text[j] == '"':
                    j += 1
                    break
                else:
                    j += 1
            emit(text[i:j])
            line += text.count('\n', i, j)
            i = j
            continue
        if c == '$' and not (i > 0 and WORD.match(text[i - 1])):
            m = DOLLAR.match(text, i)
            if m:
                tag = m.group(0)
                k = text.find(tag, m.end())
                if k < 0:
                    raise ScanError('unterminated dollar-quoted string')
                st['bodies'].append((line, text[m.end():k]))
                emit(text[i:k + len(tag)], '$$$$')
                line += text.count('\n', i, k + len(tag))
                i = k + len(tag)
                continue
        if c == ';':
            flush()
            i += 1
            continue
        emit(c)
        if c == '\n':
            line += 1
        i += 1
    flush()
    return stmts


def norm(s):
    return re.sub(r'\s+', ' ', s).strip().lower()


NAME = r'("[^"]+"|[a-z_][a-z0-9_$]*)'
QUAL = r'((?:"[^"]+"|[a-z_][a-z0-9_$]*)(?:\.(?:"[^"]+"|[a-z_][a-z0-9_$]*))?)'

PATTERNS = [
    ('drop', re.compile(r'\bdrop\b')),
    ('truncate', re.compile(r'\btruncate\b')),
    ('delete from', re.compile(r'\bdelete from\b')),
    ('alter column type', re.compile(r'\balter (?:column )?' + NAME + r' (?:set data )?type\b')),
    ('disable row level security', re.compile(r'\bdisable row level security\b')),
    ('no force row level security', re.compile(r'\bno force row level security\b')),
]

DROP_PT = re.compile(r'^drop (policy|trigger) if exists ' + NAME + r' on ' + QUAL + r'(?: restrict)?$')
DROP_FN = re.compile(r'^drop (function) if exists ' + QUAL + r' ?\([^()]*\)(?: restrict)?$')
CREATE_POLICY = re.compile(r'^create (policy) ' + NAME + r' on ' + QUAL)
CREATE_TRIGGER = re.compile(r'^create (?:or replace )?(?:constraint )?(trigger) ' + NAME + r' .*? on ' + QUAL)
CREATE_FN = re.compile(r'^create (?:or replace )?(function) ' + QUAL + r' ?\(')


def last(identifier):
    return identifier.split('.')[-1].strip('"')


def key(kind, name, table=None):
    return (kind, last(name), last(table) if table else None)


def drop_key(text):
    m = DROP_PT.match(text)
    if m:
        return key(m.group(1), m.group(2), m.group(3))
    m = DROP_FN.match(text)
    if m:
        return key(m.group(1), m.group(2))
    return None


def create_key(text):
    m = CREATE_POLICY.match(text) or CREATE_TRIGGER.match(text)
    if m:
        return key(m.group(1), m.group(2), m.group(3))
    m = CREATE_FN.match(text)
    if m:
        return key(m.group(1), m.group(2))
    return None


def check(stmts, use_raw, path, findings):
    created = {}  # key -> index of the last statement that creates it
    for idx, s in enumerate(stmts):
        k = create_key(norm(s['blank']))
        if k:
            created[k] = idx
    for idx, s in enumerate(stmts):
        text = norm(s['raw'] if use_raw else s['blank'])
        if re.match(r'do\b', norm(s['blank'])):
            if s['bodies']:
                for body_line, body in s['bodies']:
                    check(split_statements(body, body_line), True, path, findings)
                continue
            text = norm(s['raw'])  # DO 'string body': the literal is the code
        k = drop_key(text)
        if k and created.get(k, -1) > idx:
            continue
        for reason, pattern in PATTERNS:
            if pattern.search(text):
                findings.append('%s:%d: %s: %s' % (path, s['line'], reason, text[:100]))
                break


def main(paths):
    findings = []
    for path in paths:
        try:
            with open(path, encoding='utf-8') as f:
                text = f.read()
            check(split_statements(text), False, path, findings)
        except (OSError, UnicodeDecodeError, ScanError) as e:
            print('destructive-scan: cannot scan %s: %s' % (path, e), file=sys.stderr)
            return 2
    for line in findings:
        print(line)
    return 1 if findings else 0


if __name__ == '__main__':
    if len(sys.argv) < 2:
        print('usage: destructive-scan.py FILE...', file=sys.stderr)
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
