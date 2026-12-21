#!/usr/bin/env python3
"""Setup run files (INF #185, P-F01.4 F014-8): the allowlist lint, the classification and the SQL generator.

A run file `supabase/setup/runs/YYYYMMDD-<slug>.sql` holds ONLY
  - comment lines (a line that starts with `--`); two of them mean something: `-- privileged: yes` (the run needs the
    privileged role) and `-- verify:` (the line that ends the calls and starts the verify block);
  - calls `select porta_setup.<procedure>(name => value, ...);` with NAMED arguments only (a statement may span lines);
    value is a single-quoted string, true, false or an integer; before `-- verify:` the procedures are the setup
    procedures, after it only the read-only porta_setup.verify_* functions.
Anything else is refused: the check fails closed. The file is never sent to the database as it is: `sql` rebuilds every
call from the parsed tokens (strings re-quoted), so nothing outside the grammar can reach psql or the server.

usage:
  setup-run.py lint FILE                       exit 0 and print JSON {class, calls, verifies, sha256} / exit 1 with the reasons
  setup-run.py sql FILE SHA256 GIT_SHA RUN_ID [LEDGER_SHA256]
                                               print the psql script (one transaction) for a file that passed the lint;
                                               LEDGER_SHA256 (tests only) replaces the checksum recorded in the ledger
  setup-run.py emails FILE                     print the e-mail arguments of the file, one per line (the local check seeds them)
The tests are in .github/scripts/test_setup_run.py. Standard library only (Python 3.8 or newer).
"""
import hashlib
import json
import re
import sys
import unicodedata

PATH_RULE = re.compile(r"supabase/setup/runs/[0-9]{8}-[a-z0-9]+(?:-[a-z0-9]+)*\.sql")
MAX_BYTES = 64 * 1024
MAX_CALLS = 200
MAX_STRING = 200

# procedure -> {argument: kind}; kind: s string, b boolean, i integer; a trailing "?" means optional
CALLS = {
    "create_community": {"p_name": "s", "p_time_zone": "s"},
    "add_gate": {"p_community": "s", "p_gate": "s"},
    "rename_gate": {"p_community": "s", "p_gate": "s", "p_new_name": "s"},
    "set_gate_active": {"p_community": "s", "p_gate": "s", "p_active": "b"},
    "make_administrator": {"p_community": "s", "p_email": "s"},
    "remove_member": {"p_community": "s", "p_email": "s"},
    "reinstate_member": {"p_community": "s", "p_email": "s"},
}
VERIFIES = {
    "verify_community": {"p_name": "s", "p_time_zone": "s?"},
    "verify_gate": {"p_community": "s", "p_gate": "s", "p_active": "b?"},
    "verify_gate_count": {"p_community": "s", "p_active": "b", "p_expected": "i"},
    "verify_member": {"p_community": "s", "p_email": "s", "p_role": "s", "p_status": "s"},
}
PRIVILEGED_CALLS = {"make_administrator", "remove_member"}
# letters and symbols that render as blank (Hangul fillers, the braille blank, the object replacement character)
BLANK_LOOKALIKES = set("\u115f\u1160\u3164\uffa0\u2800\ufffc")

STATEMENT = re.compile(r"^select\s+porta_setup\.([a-z_]+)\s*\((.*)\)\s*;$", re.S)
STRING = re.compile(r"'(?:[^']|'')*'")
ARG = re.compile(r"\s*([a-z_]+)\s*=>\s*('(?:[^']|'')*'|true|false|-?[0-9]+)\s*(,|$)")


class RunFileError(Exception):
    pass


def split_statements(text):
    """-> list of (kind, text): ('comment', line) and ('statement', text). Raises on anything that is neither."""
    items = []
    current = []
    in_string = False
    for number, line in enumerate(text.split("\n"), 1):
        stripped = line.strip()
        if not in_string and not current:
            if stripped == "":
                continue
            if stripped.startswith("--"):
                items.append(("comment", stripped))
                continue
        # a statement line: scan for the end of the statement, outside strings
        buffer = line
        i = 0
        while i < len(buffer):
            ch = buffer[i]
            if ch == "'":
                in_string = not in_string
            elif ch == ";" and not in_string:
                current.append(buffer[: i + 1])
                if buffer[i + 1:].strip():
                    raise RunFileError("line %d: text after the end of a statement" % number)
                items.append(("statement", "\n".join(current)))
                current = []
                buffer = ""
                break
            i += 1
        else:
            if "--" in buffer and not in_string:
                raise RunFileError("line %d: a comment must be a whole line" % number)
            current.append(buffer)
    if in_string or current:
        raise RunFileError("the file ends inside a statement or a string")
    return items


def parse_args(text, signature, where):
    args = {}
    rest = text.strip()
    if rest == "":
        raise RunFileError("%s: no arguments (named arguments are required)" % where)
    position = 0
    while position < len(rest):
        match = ARG.match(rest, position)
        if not match:
            raise RunFileError("%s: arguments must be 'name => value' (string, true, false or integer)" % where)
        name, literal, comma = match.groups()
        if name in args:
            raise RunFileError("%s: argument %s given twice" % (where, name))
        if name not in signature:
            raise RunFileError("%s: unknown argument %s" % (where, name))
        kind = signature[name].rstrip("?")
        if kind == "s":
            if not literal.startswith("'"):
                raise RunFileError("%s: %s must be a string" % (where, name))
            value = literal[1:-1].replace("''", "'")
            if len(value) > MAX_STRING or re.search(r"[\x00-\x1f\x7f\\]", value):
                raise RunFileError("%s: %s is too long or holds a control character or a backslash" % (where, name))
            # PR202-04: what a reviewer sees is what the database gets: no invisible, bidirectional or separator character
            if any(unicodedata.category(ch) in ("Cc", "Cf", "Co", "Cs", "Cn", "Zl", "Zp", "Mn") or (ch != " " and unicodedata.category(ch) == "Zs")
                   or ch in BLANK_LOOKALIKES for ch in value):
                raise RunFileError("%s: %s holds an invisible, formatting or separator character" % (where, name))
        elif kind == "b":
            if literal not in ("true", "false"):
                raise RunFileError("%s: %s must be true or false" % (where, name))
            value = literal == "true"
        else:
            if not re.fullmatch(r"-?[0-9]{1,9}", literal):
                raise RunFileError("%s: %s must be an integer" % (where, name))
            value = int(literal)
        args[name] = value
        position = match.end()
        if comma and position >= len(rest):
            raise RunFileError("%s: a trailing comma after the last argument" % where)
        if not comma and position < len(rest):
            raise RunFileError("%s: arguments must be separated by commas" % where)
    missing = [n for n, k in signature.items() if not k.endswith("?") and n not in args]
    if missing:
        raise RunFileError("%s: missing argument(s) %s" % (where, ", ".join(missing)))
    return args


def lint(path, data):
    """-> dict {class, calls, verifies, sha256, privileged_reason}; raises RunFileError (one message)."""
    if not PATH_RULE.fullmatch(path):
        raise RunFileError("the path must be supabase/setup/runs/YYYYMMDD-<slug>.sql (lower case, digits, hyphens)")
    if len(data) > MAX_BYTES:
        raise RunFileError("the file is larger than %d bytes" % MAX_BYTES)
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        raise RunFileError("the file is not UTF-8")
    if "\x00" in text:
        raise RunFileError("the file holds a NUL character")
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    items = split_statements(text)
    calls, verifies = [], []
    in_verify = False
    directive = False
    for kind, body in items:
        if kind == "comment":
            marker = body.strip()
            if marker == "-- verify:":
                if in_verify:
                    raise RunFileError("'-- verify:' appears twice")
                in_verify = True
            elif marker == "-- privileged: yes":
                directive = True
            continue
        match = STATEMENT.match(body.strip())
        if not match:
            raise RunFileError("only 'select porta_setup.<procedure>(name => value, ...);' statements are allowed")
        proc, args_text = match.groups()
        table = VERIFIES if in_verify else CALLS
        if proc not in table:
            where = "after '-- verify:' only verify_* functions are allowed" if in_verify else "a call, before '-- verify:', must be a setup procedure"
            raise RunFileError("porta_setup.%s: %s" % (proc, where))
        args = parse_args(args_text, table[proc], "porta_setup.%s" % proc)
        (verifies if in_verify else calls).append({"procedure": proc, "arguments": args})
    if not calls:
        raise RunFileError("the file has no call")
    if not in_verify or not verifies:
        raise RunFileError("the file needs a '-- verify:' line followed by at least one verify_* call")
    if len(calls) + len(verifies) > MAX_CALLS:
        raise RunFileError("more than %d calls" % MAX_CALLS)
    reasons = sorted({c["procedure"] for c in calls if c["procedure"] in PRIVILEGED_CALLS})
    if directive:
        reasons.append("-- privileged: yes")
    return {
        "class": "privileged" if reasons else "routine",
        "privileged_because": reasons,
        "calls": [c["procedure"] for c in calls],
        "verifies": [v["procedure"] for v in verifies],
        "sha256": hashlib.sha256(data).hexdigest(),
        "_calls": calls,
        "_verifies": verifies,
    }


def quote(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    return "'" + value.replace("'", "''") + "'"


def call_sql(entry):
    arguments = ", ".join("%s => %s" % (name, quote(value)) for name, value in entry["arguments"].items())
    return "porta_setup.%s(%s)" % (entry["procedure"], arguments)


def sql(path, data, sha256, git_sha, run_id, ledger_sha=None):
    result = lint(path, data)
    if sha256 != result["sha256"]:
        raise RunFileError("the checksum given does not match the file")
    if not re.fullmatch(r"[0-9a-f]{40}", git_sha) or not re.fullmatch(r"[0-9]{1,20}", run_id):
        raise RunFileError("git sha or run id malformed")
    ledger_sha = ledger_sha or sha256  # tests only: a second pass of the same file under another ledger key
    if not re.fullmatch(r"[0-9a-f]{64}", ledger_sha):
        raise RunFileError("ledger checksum malformed")
    lines = [
        "\\set ON_ERROR_STOP on",
        "\\set VERBOSITY terse",
        "\\pset tuples_only on",
        "\\pset format unaligned",
        "begin;",
        "select porta_setup.run_begin(%s, %s, %s, %s) as st \\gset" % (quote(path), quote(ledger_sha), quote(git_sha), quote(run_id)),
        "select (:'st' = 'run') as go \\gset",
        "\\if :go",
    ]
    number = 0
    for entry in result["_calls"]:
        number += 1
        lines.append("select '%d %s: ' || porta_setup.run_call(%d, %s, %s);" % (number, entry["procedure"], number, quote(entry["procedure"]), call_sql(entry)))
    for entry in result["_verifies"]:
        number += 1
        lines.append("select '%d %s: ok' from (select porta_setup.run_verify(%d, %s, %s)) as v;" % (number, entry["procedure"], number, quote(entry["procedure"]), call_sql(entry)))
    lines += [
        "select 'ledger: ' || (porta_setup.run_finish() -> 'sha256')::text;",
        "\\endif",
        "commit;",
        "select 'STATE:' || :'st';",
    ]
    return "\n".join(lines) + "\n"


def main(argv):
    if len(argv) >= 3 and argv[1] in ("lint", "sql", "emails"):
        path = argv[2]
        try:
            with open(path, "rb") as handle:
                data = handle.read()
        except OSError as error:
            print("error: cannot read %s (%s)" % (path, error.__class__.__name__), file=sys.stderr)
            return 2
        try:
            if argv[1] == "emails":
                result = lint(path.replace("\\", "/"), data)
                found = sorted({str(v) for e in result["_calls"] + result["_verifies"] for k, v in e["arguments"].items() if k == "p_email"})
                print("\n".join(found))
            elif argv[1] == "lint":
                result = lint(path.replace("\\", "/"), data)
                print(json.dumps({k: v for k, v in result.items() if not k.startswith("_")}, indent=2))
            else:
                if len(argv) not in (6, 7):
                    print("usage: setup-run.py sql FILE SHA256 GIT_SHA RUN_ID [LEDGER_SHA256]", file=sys.stderr)
                    return 2
                sys.stdout.write(sql(path.replace("\\", "/"), data, argv[3], argv[4], argv[5], argv[6] if len(argv) == 7 else None))
        except RunFileError as error:
            print("error: %s: %s" % (path, error), file=sys.stderr)
            return 1
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
