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
DELETE, ALTER [COLUMN] c [SET DATA] TYPE, disable row level security, no force row level security,
ALTER TABLE ... DISABLE TRIGGER / RULE (PR122-R6-06). Patterns are matched with "quoted identifiers"
masked, so a table called "Drop Log" is not a drop (PR122-R6-07).

Not flagged (#271, approved by Lior 26 Dec 2026): TRUNCATE as an event of a top-level CREATE
TRIGGER, e.g. a BEFORE TRUNCATE trigger that refuses emptying a table. Only that event word is
skipped: the rest of the statement and every other statement are matched as usual, so a TRUNCATE
statement stays flagged. Inside a DO body nothing is skipped.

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

The exemption fails closed (PR #122 rounds 4 and 5). It is never applied inside a DO body (control
flow decides what runs). It is not applied at all in a file that:
- has a top-level set or reset statement, except set of statement_timeout, lock_timeout,
  idle_in_transaction_session_timeout, client_min_messages or check_function_bodies (with or
  without double quotes around the name);
- mentions set_config or pg_settings anywhere (a function body too);
- has a DO block that sets or resets search_path, schema, role or session authorization, resets
  anything, runs EXECUTE of anything but one plain string literal (comments are stripped first), or
  runs commit or rollback;
- has transaction control other than one begin / start transaction as the first statement together
  with one commit / end as the last (prepare transaction, savepoint, release, rollback, abort and
  anything else count as control; begin atomic ... end function bodies do not).
A grant to public, anon or authenticated that the scan cannot key (no argument list, on all
functions in schema, inside a DO block) or an alter function of the same name after the create
turns the exemption off for that function. Quoted identifiers keep their case ("F" is not f) in
every key; keywords are matched on fully lower-cased text. T array is T[]; a multi-word type the
scan does not recognise gives no key, so no exemption.

Accepted residuals, for the reviewer of the migration: function bodies are not scanned, so a function
created and then called in the same migration (select f(); call p();) runs unscanned code, also one
whose body changes the session; a DO block that builds a session change by other means than the
forms above; dynamic SQL whose text is computed (EXECUTE of a concatenation, format() or a U&'...'
string) is visible only to the human destructive-operation check. Known gaps found in the PR #144
review, not closed here (PR144-03, PR144-04):
- r20: grant execute on function public.g(int), public.f to public (a list of functions): only the
  first name is read, so a grant to public on a later name keeps the exemption;
- r21: grant ... on all functions in schema porta_private, public to public: only the first schema is read;
- r25: set standard_conforming_strings = off (or backslash_quote) changes where a string literal ends;
  the file then gets no exemption, but a plain drop table hidden by the different lexing is not found.
"""
import re
import sys


class ScanError(Exception):
    pass


# A dollar-quote tag is any letter (also non-ASCII, as in PostgreSQL's lexer), then letters, digits and underscores; case counts.
DOLLAR = re.compile(r'\$([A-Za-z_\x80-\U0010ffff][A-Za-z0-9_\x80-\U0010ffff]*)?\$')
WORD = re.compile(r'[\w$\x80-\U0010ffff]')  # identifier characters: a $ after one is part of the name (any non-ASCII character continues an identifier in PostgreSQL)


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
    return ''.join(out).strip()


# String literals (E'..' with backslash escapes, plain '..', dollar-quoted $tag$..$tag$) are skipped as whole
# tokens, so a stray " inside a string never pairs with another one (PR144-02).
TOKEN = re.compile(r"""(?<![\w$\x80-\U0010ffff])[eE]'(?:\\.|[^'\\]|'')*'|'(?:[^']|'')*'|(?<![\w$\x80-\U0010ffff])(?P<d>\$(?:[A-Za-z_\x80-\U0010ffff][A-Za-z0-9_\x80-\U0010ffff]*)?\$).*?(?P=d)|(?P<q>"(?:[^"]|"")*")""", re.S)


def mask_quoted(s):
    """"Quoted identifiers" replaced by "q": what is inside them is a name, never a keyword. Strings are kept."""
    return TOKEN.sub(lambda m: '"q"' if m.group('q') else m.group(0), s)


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
    ('disable trigger or rule', re.compile(r'\bdisable (?:trigger|rule)\b')),
]

DROP_PT = re.compile(r'^drop (policy|trigger) if exists ' + NAME + r' on ' + QUAL + r'(?: restrict)?$')
DROP_FN = re.compile(r'^drop function if exists ' + QUAL + r' ?\(')
CREATE_POLICY = re.compile(r'^create (policy) ' + NAME + r' on ' + QUAL)
CREATE_TRIGGER = re.compile(r'^create (?:or replace )?(?:constraint )?(trigger) ' + NAME + r' (?:"(?:[^"]|"")*"(?!")|[^"])*? on ' + QUAL)
CREATE_FN = re.compile(r'^create (?:or replace )?function ' + QUAL + r' ?\(')

# The head of CREATE TRIGGER up to ON, matched on the masked, lower-cased statement (a quoted identifier is "q").
# Group 1 is everything before the events, group 2 the event list.
COLUMN = r'(?:"q"|[a-z_][a-z0-9_$]*)'
EVENT = r'(?:insert|delete|truncate|update(?: of ' + COLUMN + r'(?: ?, ?' + COLUMN + r')*)?)'
TRIGGER_HEAD = re.compile(r'^(create (?:or replace )?(?:constraint )?trigger ' + COLUMN + r' (?:before|after|instead of) )'
                          r'(' + EVENT + r'(?: or ' + EVENT + r')*)(?= on )')

ALIASES = {
    'int': 'integer', 'int4': 'integer', 'int2': 'smallint', 'int8': 'bigint', 'bool': 'boolean',
    'float8': 'double precision', 'float4': 'real', 'varchar': 'character varying', 'char': 'character',
    'bpchar': 'character', 'decimal': 'numeric', 'timestamptz': 'timestamp with time zone',
    'timetz': 'time with time zone', 'float': 'double precision', 'timestamp': 'timestamp without time zone',
    'time': 'time without time zone', 'bit varying': 'bit varying', 'varbit': 'bit varying',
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
        fl = re.search(r'(?:^|\s)float ?\( ?(\d+) ?\)', a)  # float(n): real up to 24 bits, else double precision
        if fl:
            a = a.replace(fl.group(0), ' real' if int(fl.group(1)) <= 24 else ' double precision').strip()
        a = ' '.join(re.sub(r'\([^()]*\)', '', a).split())
        a = re.sub(r' array(?: ?\[\d*\])?$', '[]', a)  # T array and T array[n] are T[]
        words = a.split(' ')
        if len(words) > 1 and not any(a == t or a.startswith(t + ' ') or a.startswith(t + '[') for t in MULTIWORD):
            a = ' '.join(words[1:])  # the first word is the argument name
        suffix = re.search(r'(\[\d*\])*$', a).group(0)
        base = a[:len(a) - len(suffix)].strip()
        base = re.sub(r'^(?:pg_catalog|public|"public")\.', '', base)  # public is the default schema of a type
        base = ALIASES.get(base, base)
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


def lnorm(s):
    """Fully lower-cased, whitespace-collapsed text: for matching keywords, never for deriving keys."""
    return re.sub(r'\s+', ' ', s).strip().lower()


GRANT_ROLES = re.compile(r'\bto\b.*\b(?:public|anon|authenticated)\b')
GRANT_FN = re.compile(r'^grant .*? on (?:function|routine) ' + QUAL)
GRANT_ALL_FN = re.compile(r'^grant .*? on all (?:functions|routines) in schema ' + QUAL)
ALTER_FN = re.compile(r'^alter (?:function|routine) ' + QUAL)
OWNER_TO_POSTGRES = re.compile(r'\) owner to (?:postgres|"postgres")$')
UNKEYED = 'a later grant or alter function that the scan cannot key after re-create'


def unkeyed_change(s, key):
    """True if statement s may change the privileges of function `key` in a form the scan cannot key."""
    blank, raw = lnorm(s['blank']), lnorm(s['raw'])
    if re.match(r'do\b', blank):
        return bool(re.search(r'\bgrant\b', raw) and GRANT_ROLES.search(raw))
    m = ALTER_FN.match(norm(s['blank']))
    if m and qname(m.group(1)) == key[1]:
        return not OWNER_TO_POSTGRES.search(norm(s['blank']))
    if blank.startswith('grant ') and GRANT_ROLES.search(blank):
        m = GRANT_FN.match(norm(s['blank']))
        if m:
            return qname(m.group(1)) == key[1]
        m = GRANT_ALL_FN.match(norm(s['blank']))
        if m:
            return parts(m.group(1))[-1] == key[1][0]
    return False


def missing_privileges(stmts, key, after):
    """What D-78 still asks for after statement index `after` for the function `key`."""
    revoked_public, regranted, ever_revoked, named = False, False, False, set()
    for s in stmts[after + 1:]:
        p = privilege_stmt(norm(s['blank']))
        if not p:
            if unkeyed_change(s, key):
                return [UNKEYED]
            continue
        if key not in p[1]:
            verb, roles = p[0], p[2]
            if verb == 'grant' and 'public' in roles and any(k[1] == key[1] for k in p[1]):
                return [UNKEYED]  # the same name with other types: another overload, or another spelling of this one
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


# --- when the exemption cannot be trusted: fail closed ------------------------------------------

SESSION_REASON = 'the file changes session settings (set, reset, set_config)'
TRANSACTION_REASON = 'the file controls the transaction'
UNICODE_REASON = 'the file uses U&"..." identifiers, whose names the scan does not decode'
SET_OR_RESET = re.compile(r'^(?:set|reset)\b')
HARMLESS_SET = re.compile(
    r'^set (?:(?:session|local) )?"?(?:statement_timeout|lock_timeout|idle_in_transaction_session_timeout'
    r'|client_min_messages|check_function_bodies)"? ?(?:=|to\b)')
SESSION_IN_DO = re.compile(
    r'\b(?:set|reset)\s*(?:(?:session|local)\s*)?"?(?:search_path|schema|role|session\s*authorization'
    r'|session_authorization)\b|\breset\b')
STRING_LITERAL = re.compile(r"'(?:[^']|'')*'")
UNICODE_ID = re.compile(r'\bu&\s*"')
PRIVILEGE_EXECUTE = re.compile(r'\s+on\b|\s*,')
EXECUTE_LITERAL = re.compile(r"\s*'(?:[^']|'')*'\s*(?:;|using\b|$)")
DO_STRING = re.compile(r"^do\s+(?:language\s+\w+\s+)?'((?:[^']|'')*)'(?:\s+language\s+\w+)?$", re.S | re.I)
TX_ANY = re.compile(r'^(?:begin|commit|rollback|end|abort|start transaction|prepare transaction|savepoint|release)\b')
TX_OPEN = re.compile(r'^(?:begin|start transaction)(?: transaction| work)?$')
TX_CLOSE = re.compile(r'^(?:commit|end)(?: transaction| work)?$')
CREATE_ATOMIC = re.compile(r'^create (?:or replace )?(?:function|procedure)\b.*\bbegin atomic\b')


def literal_texts(text, depth=3):
    """The string literals of a DO body read as SQL: their comments removed, their quotes undoubled (EXECUTE '...')."""
    out = []
    for m in STRING_LITERAL.finditer(text):
        inner = m.group(0)[1:-1].replace("''", "'")
        try:
            stripped = ';'.join(st['raw'] for st in split_statements(inner))  # line breaks kept: a -- comment ends there
        except ScanError:
            stripped = inner  # not valid on its own: read as it is
        out.append(lnorm(stripped))
        if depth > 0:
            out.extend(literal_texts(stripped, depth - 1))
    return out


def do_reason(s):
    """Why a DO statement cannot be trusted (None when it can): its body is read without its comments."""
    bodies = [b for _, b in s['bodies']]
    if not bodies:  # DO 'string body'
        m = DO_STRING.match(re.sub(r'\s+', ' ', s['raw']).strip())
        if not m:
            return SESSION_REASON
        bodies = [m.group(1).replace("''", "'")]
    for body in bodies:
        joined = ';'.join(st['raw'] for st in split_statements(body))
        text = lnorm(joined)
        if SESSION_IN_DO.search(text) or any(SESSION_IN_DO.search(t) for t in literal_texts(joined)):
            return SESSION_REASON
        for m in re.finditer(r'\bexecute\b', text):
            if PRIVILEGE_EXECUTE.match(text, m.end()):
                continue  # grant/revoke execute on ...: the privilege, not the statement
            if not EXECUTE_LITERAL.match(text, m.end()):
                return SESSION_REASON  # EXECUTE of anything but one string literal
        if re.search(r'\b(?:commit|rollback)\b', text):
            return TRANSACTION_REASON
    return None


def transaction_reason(stmts):
    """The only transaction control allowed is begin first and commit/end last, together."""
    control, atomic = [], False
    for idx, s in enumerate(stmts):
        blank = lnorm(s['blank'])
        if atomic:  # the body of a SQL-standard function: begin atomic ... end
            atomic = blank != 'end'
            continue
        if CREATE_ATOMIC.match(mask_quoted(blank)):
            atomic = True
            continue
        if TX_ANY.match(blank):
            control.append((idx, blank))
    if not control:
        return None
    if (len(control) == 2 and control[0][0] == 0 and TX_OPEN.match(control[0][1])
            and control[1][0] == len(stmts) - 1 and TX_CLOSE.match(control[1][1])):
        return None
    return TRANSACTION_REASON


def no_exemption_reason(stmts):
    """Why the exemption cannot be trusted in this file (None when it can).

    The match of a drop with its re-create and of a grant with its function assumes the default
    search_path and role, and that the statements run as one unit. A file with any top-level set or
    reset (other than a few harmless parameters), a set_config or pg_settings anywhere, a DO block
    that changes the session or runs anything but a plain string with EXECUTE, or transaction
    control other than one begin first and one commit last, is scanned with no exemption at all.
    """
    for s in stmts:
        blank, raw = lnorm(s['blank']), lnorm(s['raw'])
        if 'set_config' in raw or 'pg_settings' in raw or 'standard_conforming_strings' in raw:
            return SESSION_REASON
        if UNICODE_ID.search(raw):
            return UNICODE_REASON
        if re.match(r'do\b', blank):
            reason = do_reason(s)
            if reason:
                return reason
        elif SET_OR_RESET.match(blank) and not HARMLESS_SET.match(blank):
            return SESSION_REASON
    return transaction_reason(stmts)


def without_truncate_event(low):
    """`low` with the TRUNCATE event of a CREATE TRIGGER masked; any other statement unchanged (#271)."""
    m = TRIGGER_HEAD.match(low)
    if not m:
        return low
    events = ' or '.join('"q"' if e == 'truncate' else e for e in m.group(2).split(' or '))
    return m.group(1) + events + low[m.end():]


def check(stmts, use_raw, path, findings, no_exempt=None, in_do=False):
    """no_exempt: why no drop is exempted here (a reason string) or None. in_do: these are statements of a DO body."""
    created = {}  # key -> index of the last statement that creates it
    for idx, s in enumerate(stmts):
        k = create_key(norm(s['blank']))
        if k:
            created[k] = idx
    for idx, s in enumerate(stmts):
        src = s['raw'] if use_raw else s['blank']
        text = norm(src)
        if re.match(r'do\b', lnorm(s['blank'])):
            if s['bodies']:
                for body_line, body in s['bodies']:
                    # What runs in a DO body depends on its control flow: nothing is exempted there.
                    check(split_statements(body, body_line), True, path, findings, 'inside a DO block', in_do=True)
                continue
            src = s['raw']  # DO 'string body': the literal is the code
            text = norm(src)
        k = drop_key(text)
        if k and created.get(k, -1) > idx and not no_exempt:
            gaps = missing_privileges(stmts, k, created[k]) if k[0] == 'function' else []
            if gaps:
                findings.append('%s:%d: drop function re-created without its privileges restored (D-78): %s: %s'
                                % (path, s['line'], '; '.join(gaps), text[:100]))
            continue
        low = norm(mask_quoted(src)).lower()  # keywords are matched on fully lower-cased text with "quoted identifiers" masked
        matched = low if in_do else without_truncate_event(low)
        for reason, pattern in PATTERNS:
            if pattern.search(matched):
                if reason == 'drop' and no_exempt:
                    reason += ' (no exemption: %s)' % no_exempt
                findings.append('%s:%d: %s: %s' % (path, s['line'], reason, low[:100]))
                break


def main(paths):
    # A finding quotes the statement, which may hold any character; a console with a narrow code page must not crash the report.
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, 'reconfigure'):
            stream.reconfigure(encoding='utf-8', errors='replace')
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
