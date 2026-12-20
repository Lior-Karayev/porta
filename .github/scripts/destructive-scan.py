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

Flagged: drop (any object, also ALTER TABLE ... DROP ...), truncate, delete from, MERGE ... THEN
DELETE, ALTER [COLUMN] c [SET DATA] TYPE, disable row level security, no force row level security.

Not flagged (D-78, proposed): DROP POLICY / TRIGGER / FUNCTION IF EXISTS (no CASCADE) that the
same migration re-creates later in the file, the idempotent redefinition pattern. The match is
exact: policy and trigger by schema-qualified table and name, function by schema-qualified name
and the normalised argument types (an unqualified name means schema public). A different schema,
a different overload or a drop without the re-create stays blocked.

D-78 privilege condition, functions only: a re-created function gets the default grants again, so
after the last create of that exact function (same key; statements before it do not count) the
migration must contain (a) a revoke of execute (or all) on it from public and (b) for each of
anon and authenticated a grant or revoke of execute (or all) on it that names that role. Without
both the drop is flagged, and the finding says what is missing. Only the last statement about
public counts: a grant to public after the revoke undoes it.

The exemption fails closed (PR #122 round 4): it is never applied inside a DO body (control flow
decides what runs), and not at all in a file that changes search_path or the role (set [session|
local] search_path / role / session authorization, reset, set_config of those), or that contains
top-level transaction control (begin, commit, rollback, end). Quoted identifiers keep their case
("F" is not f). T array is T[]; a multi-word type the scan does not recognise gives no key, so no
exemption.

Residual, for the reviewer: function bodies are not scanned, so a function created and then called
in the same migration (select f(); call p();) runs unscanned code.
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


QUOTED_OR_PLAIN = re.compile(r'"(?:[^"]|"")*"|[^"]+|"')


def norm(s):
    """Collapse whitespace and lower-case, except inside "quoted identifiers" (their case is significant)."""
    out = []
    for m in QUOTED_OR_PLAIN.finditer(s):
        part = m.group(0)
        out.append(part if part.startswith('"') and len(part) > 1 else re.sub(r'\s+', ' ', part).lower())
    return re.sub(r' +', ' ', ''.join(out)).strip()


NAME = r'("[^"]+"|[a-z_][a-z0-9_$]*)'
QUAL = r'((?:"[^"]+"|[a-z_][a-z0-9_$]*)(?:\.(?:"[^"]+"|[a-z_][a-z0-9_$]*))?)'

PATTERNS = [
    ('drop', re.compile(r'\bdrop\b')),
    ('truncate', re.compile(r'\btruncate\b')),
    ('delete from', re.compile(r'\bdelete from\b')),
    ('merge ... then delete', re.compile(r'\bthen delete\b')),
    ('alter column type', re.compile(r'\balter (?:column )?' + NAME + r' (?:set data )?type\b')),
    ('disable row level security', re.compile(r'\bdisable row level security\b')),
    ('no force row level security', re.compile(r'\bno force row level security\b')),
]

DROP_PT = re.compile(r'^drop (policy|trigger) if exists ' + NAME + r' on ' + QUAL + r'(?: restrict)?$')
DROP_FN = re.compile(r'^drop function if exists ' + QUAL + r' ?\(')
CREATE_POLICY = re.compile(r'^create (policy) ' + NAME + r' on ' + QUAL)
CREATE_TRIGGER = re.compile(r'^create (?:or replace )?(?:constraint )?(trigger) ' + NAME + r' .*? on ' + QUAL)
CREATE_FN = re.compile(r'^create (?:or replace )?function ' + QUAL + r' ?\(')

ALIASES = {
    'int': 'integer', 'int4': 'integer', 'int2': 'smallint', 'int8': 'bigint', 'bool': 'boolean',
    'float8': 'double precision', 'float4': 'real', 'varchar': 'character varying', 'char': 'character',
    'bpchar': 'character', 'decimal': 'numeric', 'timestamptz': 'timestamp with time zone',
    'timetz': 'time with time zone',
}
MULTIWORD = ('double precision', 'character varying', 'character', 'timestamp with time zone',
             'timestamp without time zone', 'time with time zone', 'time without time zone',
             'bit varying', 'interval')


def parts(qual):
    return [m.group(1) if m.group(1) is not None else m.group(2).lower()
            for m in re.finditer(r'"([^"]+)"|([^."]+)', qual)]


def qname(qual):
    """(schema, name); an unqualified name is in schema public."""
    p = parts(qual)
    return (p[-2] if len(p) > 1 else 'public', p[-1])


def ident(name):
    return parts(name)[-1]


def paren_args(text, start):
    """(text inside the parentheses that open at text[start], text after them) or None."""
    depth = 0
    for i in range(start, len(text)):
        if text[i] == '(':
            depth += 1
        elif text[i] == ')':
            depth -= 1
            if depth == 0:
                return text[start + 1:i], text[i + 1:].strip()
    return None


def split_top(s):
    out, depth, cur = [], 0, []
    for c in s:
        if c == ',' and depth == 0:
            out.append(''.join(cur))
            cur = []
            continue
        depth += (c == '(') - (c == ')')
        cur.append(c)
    out.append(''.join(cur))
    return out


def arg_types(args):
    """Identity argument types of a function signature (names, modes, defaults and OUT args dropped).

    None when a type is not recognised (an unknown multi-word type): the caller then has no key.
    """
    types = []
    for a in split_top(args):
        a = re.split(r' default | = ', ' ' + a.strip() + ' ', maxsplit=1)[0].strip()
        if not a:
            continue
        m = re.match(r'(inout|in|out|variadic) ', a)
        mode = m.group(1) if m else None
        if m:
            a = a[m.end():]
        if mode == 'out':
            continue
        a = ' '.join(re.sub(r'\([^()]*\)', '', a).split())
        a = re.sub(r' array(?: ?\[\d*\])?$', '[]', a)  # T array and T array[n] are T[]
        words = a.split(' ')
        if len(words) > 1 and not any(a == t or a.startswith(t + ' ') or a.startswith(t + '[') for t in MULTIWORD):
            a = ' '.join(words[1:])  # the first word is the argument name
        suffix = re.search(r'(\[\d*\])*$', a).group(0)
        base = a[:len(a) - len(suffix)].strip()
        base = ALIASES.get(base.replace('pg_catalog.', ''), base.replace('pg_catalog.', ''))
        if ' ' in base and base not in MULTIWORD:
            return None  # a type this scan does not recognise: no key, so no exemption
        types.append(base + suffix)
    return tuple(types)


def drop_key(text):
    m = DROP_PT.match(text)
    if m:
        return (m.group(1), qname(m.group(3)), ident(m.group(2)))
    m = DROP_FN.match(text)
    if m:
        got = paren_args(text, m.end() - 1)
        types = arg_types(got[0]) if got and got[1] in ('', 'restrict') else None
        if types is not None:
            return ('function', qname(m.group(1)), types)
    return None


def create_key(text):
    m = CREATE_POLICY.match(text) or CREATE_TRIGGER.match(text)
    if m:
        return (m.group(1), qname(m.group(3)), ident(m.group(2)))
    m = CREATE_FN.match(text)
    if m:
        got = paren_args(text, m.end() - 1)
        types = arg_types(got[0]) if got else None
        if types is not None:
            return ('function', qname(m.group(1)), types)
    return None


PRIV_HEAD = re.compile(r'^(grant|revoke) (grant option for )?(execute|all(?: privileges)?) on (?:function|routine) ')
ROLE_TAIL = re.compile(r' (?:with grant option|granted by \S+|cascade|restrict)$')
RESTORE_ROLES = ('anon', 'authenticated')


def privilege_stmt(text):
    """(verb, [function keys], [roles]) of an exact GRANT/REVOKE EXECUTE ON FUNCTION f(args)[, ...], else None.

    revoke grant option for ... is not a revoke of the privilege and does not count.
    """
    m = PRIV_HEAD.match(text)
    if not m or m.group(2):
        return None
    verb, keys, rest = m.group(1), [], text[m.end():]
    while True:
        q = re.match(QUAL + r' ?\(', rest)
        if not q:
            return None
        got = paren_args(rest, q.end() - 1)
        if not got:
            return None
        types = arg_types(got[0])
        if types is None:
            return None
        keys.append(('function', qname(q.group(1)), types))
        rest = got[1]
        if not rest.startswith(','):
            break
        rest = rest[1:].strip()
    m = re.match(r'(to|from) (.+)$', rest)
    if not m:
        return None
    roles = m.group(2)
    while ROLE_TAIL.search(roles):
        roles = ROLE_TAIL.sub('', roles)
    return verb, keys, [ident(r.strip().removeprefix('group ').strip()) for r in roles.split(',')]


def missing_privileges(stmts, key, after):
    """What D-78 still asks for after statement index `after` for the function `key`."""
    revoked_public, regranted, ever_revoked, named = False, False, False, set()
    for s in stmts[after + 1:]:
        p = privilege_stmt(norm(s['blank']))
        if not p or key not in p[1]:
            continue
        verb, _, roles = p
        if 'public' in roles:  # only the last statement about public counts
            revoked_public, regranted = verb == 'revoke', verb == 'grant'
            ever_revoked = ever_revoked or revoked_public
        named.update(r for r in roles if r in RESTORE_ROLES)
    gaps = [] if revoked_public else ['missing revoke from public after re-create']
    if regranted and ever_revoked:
        gaps = ['grant to public after the revoke undoes it']
    gaps += ['missing grant or revoke for %s after re-create' % r for r in RESTORE_ROLES if r not in named]
    return gaps


SESSION_STMT = re.compile(r'^(?:set (?:(?:session|local) )?(?:search_path|role|session authorization)\b|reset\b)')
SESSION_ANY = re.compile(r"\bset (?:(?:session|local) )?(?:search_path|role|session authorization)\b|\breset\b")
SESSION_FN = re.compile(r"set_config\s*\(\s*'(?:search_path|role|session_authorization)'")
TRANSACTION = re.compile(r'^(?:begin|commit|rollback|end|abort|start transaction)\b')


def no_exemption_reason(stmts):
    """Why the exemption cannot be trusted in this file (None when it can).

    The match of a drop with its re-create and of a grant with its function assumes the default
    search_path and role, and that the statements run as one unit: a file that changes them, or
    ends the transaction, is scanned with no exemption at all.
    """
    for s in stmts:
        blank, raw = norm(s['blank']), norm(s['raw'])
        is_do = re.match(r'do\b', blank)
        if SESSION_FN.search(raw) or (SESSION_ANY.search(raw) if is_do else SESSION_STMT.match(blank)):
            return 'the file changes search_path or the role'
        if not is_do and TRANSACTION.match(blank):
            return 'the file controls the transaction'
    return None


def check(stmts, use_raw, path, findings, no_exempt=None):
    """no_exempt: why no drop is exempted here (a reason string) or None."""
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
                    # What runs in a DO body depends on its control flow: nothing is exempted there.
                    check(split_statements(body, body_line), True, path, findings, 'inside a DO block')
                continue
            text = norm(s['raw'])  # DO 'string body': the literal is the code
        k = drop_key(text)
        if k and created.get(k, -1) > idx and not no_exempt:
            gaps = missing_privileges(stmts, k, created[k]) if k[0] == 'function' else []
            if gaps:
                findings.append('%s:%d: drop function re-created without its privileges restored (D-78): %s: %s'
                                % (path, s['line'], '; '.join(gaps), text[:100]))
            continue
        for reason, pattern in PATTERNS:
            if pattern.search(text):
                if reason == 'drop' and no_exempt:
                    reason += ' (no exemption: %s)' % no_exempt
                findings.append('%s:%d: %s: %s' % (path, s['line'], reason, text[:100]))
                break


def main(paths):
    findings = []
    for path in paths:
        try:
            with open(path, encoding='utf-8') as f:
                text = f.read()
            stmts = split_statements(text)
            check(stmts, False, path, findings, no_exemption_reason(stmts))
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
