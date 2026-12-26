#!/usr/bin/env bash
# Self-test of the deployment scripts that needs no database (D-77, PR #122): the destructive scan,
# the release check on a throwaway git repository, the Edge Function name check, the password mask,
# the backup encryption round trip, the argument order of the function deploy, and the log lint.
# Run by the "Deploy simulation" job. Exit 0 = every case behaved as expected.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY="$HERE/supabase-deploy.sh"
SCAN="$HERE/destructive-scan.py"
LINT="$HERE/lint-deploy-logging.sh"
PY="${PYTHON:-python3}"
export PYTHON="$PY"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
failures=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }

# ---------------------------------------------------------------- destructive scan (F4)

scan_case() { # <flag|clean> <name> <sql> [expected text in the output]
  local want="$1" name="$2" out rc=0
  printf '%b' "$3" > "$T/m.sql"
  out="$("$PY" "$SCAN" "$T/m.sql")" || rc=$?
  if [ "$want" = flag ] && [ "$rc" = 1 ] && { [ -z "${4:-}" ] || [[ "$out" == *"$4"* ]]; }; then pass "scan flags: $name"
  elif [ "$want" = clean ] && [ "$rc" = 0 ] && [ -z "$out" ]; then pass "scan clean: $name"
  else fail "scan $want: $name (exit $rc: $out)"; fi
}

# D-78: privilege statements that restore a re-created function's grants (the full set; a case removes or moves parts).
priv() { # <schema.name> <argument types>
  printf 'revoke execute on function %s(%s) from public;\ngrant execute on function %s(%s) to authenticated;\nrevoke execute on function %s(%s) from anon;\n' "$1" "$2" "$1" "$2" "$1" "$2"
}
DROP_F='drop function if exists public.f(int);\n'
CREATE_F='create function public.f(a int) returns int language sql as $$ select 1 $$;\n'
RP='revoke execute on function public.f(int) from public;\n'
GA='grant execute on function public.f(int) to anon;\n'
GU='grant execute on function public.f(int) to authenticated;\n'

scan_case flag  'drop table'                       'drop table t;\n'
scan_case flag  'drop column'                      'alter table t drop column c;\n'
scan_case flag  'truncate'                         'truncate t;\n'
scan_case flag  'delete from'                      'delete from t where x = 1;\n'
scan_case flag  'delete split over lines'          'delete\n  from t;\n'
scan_case flag  'alter column type'                'alter table t alter column c type text;\n'
scan_case flag  'alter column set data type'       'alter table t alter column c set data type text;\n'
scan_case flag  'alter without COLUMN'             'alter table t alter c type text;\n'
scan_case flag  'alter column split over lines'    'alter table t\n  alter column c\n  type text;\n'
scan_case flag  'disable row level security'       'alter table t disable row level security;\n'
scan_case flag  'no force row level security'      'alter table t no force row level security;\n'
scan_case flag  'drop inside a DO block'           'do $$ begin drop table t; end $$;\n'
scan_case flag  'EXECUTE of a dropping string'     "do \$\$ begin execute 'drop table t'; end \$\$;\n"
scan_case flag  'drop policy without a re-create'  'drop policy if exists "p" on public.t;\n'
scan_case flag  'drop policy without IF EXISTS'    'drop policy "p" on public.t;\ncreate policy "p" on public.t for select using (true);\n'
scan_case flag  'drop function with CASCADE'       'drop function if exists public.f(int) cascade;\ncreate function public.f(a int) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'drop function, create is another overload' 'drop function if exists public.f(int);\ncreate function public.f(a int, b int) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'drop function, create has another type'     'drop function if exists public.f(int);\ncreate function public.f(a text) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'drop function, create has no arguments'     'drop function if exists public.f(int);\ncreate function public.f() returns int language sql as $$ select 1 $$;\n'
scan_case flag  'drop function, create in another schema'    'drop function if exists public.f(int);\ncreate function audit.f(int) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'unqualified drop means public'              'drop function if exists f(int);\ncreate function audit.f(int) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'drop policy, create in another schema'      'drop policy if exists "p" on porta_private.t;\ncreate policy "p" on public.t for select using (true);\n'
scan_case flag  'drop trigger, create in another schema'     'drop trigger if exists trg on public.t;\ncreate trigger trg before insert on audit.t for each row execute function f();\n'
scan_case flag  'drop function without an argument list'     'drop function if exists public.f;\ncreate function public.f(int) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'drop several functions'                     'drop function if exists public.f(int), public.g(int);\ncreate function public.f(int) returns int language sql as $$ select 1 $$;\n'
scan_case flag  'merge then delete'                          'merge into t using s on t.id = s.id when matched then delete;\n'
scan_case flag  'drop trigger on another table'    'drop trigger if exists trg on public.a;\ncreate trigger trg before insert on public.b for each row execute function f();\n'
scan_case flag  'drop after the re-create'         'create policy "p" on public.t for select using (true);\ndrop policy if exists "p" on public.t;\n'
scan_case flag  'line number after comments'       '-- one\n-- two\ndrop table t;\n' 'm.sql:3:'
scan_case flag  'second statement of a file'       'select 1;\n\ndrop table t;\n' 'm.sql:3:'
scan_case clean 'drop in a line comment'           '-- drop table t;\nselect 1;\n'
scan_case clean 'drop in a block comment'          '/* drop table t;\n   delete from t; */ select 1;\n'
scan_case clean 'drop in a nested block comment'   '/* a /* drop table t; */ delete from t; */ select 1;\n'
scan_case clean 'drop in a string literal'         "select 'drop table t; delete from t';\n"
scan_case clean 'semicolon in a string'            "insert into t values ('a;b');\n"
scan_case clean 'delete inside a function body'    'create function f() returns void language plpgsql as $$ begin delete from t; end $$;\n'
scan_case clean 'ON DELETE CASCADE'                'create table t (a int references u(id) on delete cascade);\n'
scan_case clean 'delete trigger event'             'create trigger trg after delete on public.t for each row execute function f();\n'
scan_case clean 'set default'                      'alter table t alter column c set default 1;\n'
scan_case clean 'alter type add value'             "alter type e add value 'x';\n"
scan_case clean 'drop+create policy'               'drop policy if exists "p" on public.t;\ncreate policy "p" on public.t for select using (true);\n'
scan_case clean 'drop+create trigger'              'drop trigger if exists trg on public.t;\ncreate trigger trg before insert on public.t for each row execute function f();\n'
scan_case clean 'drop+create function, names and aliases differ' 'drop function if exists public.f(int);\ncreate or replace function public.f(a integer) returns int language sql as $$ select 1 $$;\n'"$(priv public.f 'int')"
scan_case clean 'drop+create function, default and OUT args'   'drop function if exists public.f(int);\ncreate function public.f(a int default 1, out b int) language sql as $$ select 1 $$;\n'"$(priv public.f 'int')"
scan_case clean 'drop+create function, multiword types'        'drop function if exists f(double precision, timestamptz);\ncreate function public.f(x double precision, y timestamp with time zone) returns int language sql as $$ select 1 $$;\n'"$(priv public.f 'double precision, timestamptz')"
scan_case clean 'drop+create function, typmod ignored'         'drop function if exists f(varchar);\ncreate function public.f(a varchar(10)) returns int language sql as $$ select 1 $$;\n'"$(priv public.f 'varchar')"
scan_case clean 'unqualified drop, public-qualified create'    'drop policy if exists "p" on t;\ncreate policy "p" on public.t for select using (true);\n'
scan_case clean 'drop+create function in another schema'       'drop function if exists audit.f(int);\ncreate function audit.f(int) returns int language sql as $$ select 1 $$;\n'"$(priv audit.f 'int')"
scan_case clean 'dollar tag in a function'         'create function f() returns void language plpgsql as $body$ begin truncate t; end $body$;\n'

# D-78 privilege condition: after the create, revoke from public and an explicit grant or revoke for anon and authenticated.
MISS_PUB='missing revoke from public after re-create'
MISS_ANON='missing grant or revoke for anon after re-create'
MISS_AUTH='missing grant or revoke for authenticated after re-create'
scan_case clean 'D-78 full set: revoke public, grant anon, grant authenticated' "$DROP_F$CREATE_F$RP$GA$GU"
scan_case clean 'D-78 revoke all from public, anon and authenticated in one statement' "$DROP_F$CREATE_F"'revoke all on function public.f(int) from public, anon, authenticated;\n'
scan_case clean 'D-78 create or replace after the drop, grants named by role list' "$DROP_F"'create or replace function public.f(a int) returns int language sql as $$ select 1 $$;\nrevoke all privileges on function public.f(int) from public;\ngrant execute on function public.f(int) to anon, authenticated;\n'
scan_case clean 'D-78 privileges on other statements in between'   "$DROP_F$CREATE_F"'select 1;\n'"$RP$GA"'comment on function public.f(int) is '"'x'"';\n'"$GU"
scan_case clean 'D-78 create or replace without a drop (not exempted, nothing dropped)' 'create or replace function public.f(a int) returns int language sql as $$ select 1 $$;\n'
scan_case clean 'D-78 create without a drop and without privileges'  "$CREATE_F"
scan_case flag  'D-78 no privilege statement at all'              "$DROP_F$CREATE_F" "$MISS_PUB"
scan_case flag  'D-78 no revoke from public'                      "$DROP_F$CREATE_F$GA$GU" "$MISS_PUB"
scan_case flag  'D-78 grant to public is not a revoke from public' "$DROP_F$CREATE_F"'grant execute on function public.f(int) to public;\n'"$GA$GU" "$MISS_PUB"
scan_case flag  'D-78 revoke from public but nothing about anon'  "$DROP_F$CREATE_F$RP$GU" "$MISS_ANON"
scan_case flag  'D-78 revoke from public but nothing about authenticated' "$DROP_F$CREATE_F$RP$GA" "$MISS_AUTH"
scan_case flag  'D-78 revoke from public only'                     "$DROP_F$CREATE_F$RP" "$MISS_ANON; $MISS_AUTH"
scan_case flag  'D-78 grants placed before the create'             "$DROP_F$RP$GA$GU$CREATE_F" "$MISS_PUB; $MISS_ANON; $MISS_AUTH"
scan_case flag  'D-78 grants before the drop'                      "$RP$GA$GU$DROP_F$CREATE_F" "$MISS_PUB"
scan_case flag  'D-78 grants on another signature (overload)'      "$DROP_F$CREATE_F"'revoke execute on function public.f(int, int) from public;\ngrant execute on function public.f(int, int) to anon, authenticated;\n' "$MISS_PUB"
scan_case flag  'D-78 grants on another schema'                    "$DROP_F$CREATE_F"'revoke execute on function audit.f(int) from public;\ngrant execute on function audit.f(int) to anon, authenticated;\n' "$MISS_PUB"
scan_case flag  'D-78 grants on another function name'             "$DROP_F$CREATE_F"'revoke execute on function public.g(int) from public;\ngrant execute on function public.g(int) to anon, authenticated;\n' "$MISS_PUB"
scan_case flag  'D-78 grants on all functions in schema do not count' "$DROP_F$CREATE_F"'revoke execute on all functions in schema public from public;\ngrant execute on all functions in schema public to anon, authenticated;\n' 'the scan cannot key'
scan_case flag  'D-78 revoke grant option for is not a revoke'     "$DROP_F$CREATE_F"'revoke grant option for execute on function public.f(int) from public;\n'"$GA$GU" "$MISS_PUB"
scan_case flag  'D-78 privilege other than execute does not count' "$DROP_F$CREATE_F"'revoke usage on schema public from public;\n'"$GA$GU" "$MISS_PUB"
scan_case flag  'D-78 reports the drop line'                       'select 1;\n'"$DROP_F$CREATE_F" 'm.sql:2:'
scan_case flag  'D-78 does not relax CASCADE'                      'drop function if exists public.f(int) cascade;\n'"$CREATE_F$RP$GA$GU"
scan_case flag  'D-78 function dropped without a re-create, privileges present' "$DROP_F$RP$GA$GU"
scan_case flag  'D-78 policy exemption unchanged: no privilege needed, drop without create still flagged' 'drop policy if exists "p" on public.t;\n'
scan_case clean 'D-78 policy and trigger exemption unchanged (no privilege statements needed)' 'drop policy if exists "p" on public.t;\ncreate policy "p" on public.t for select using (true);\ndrop trigger if exists trg on public.t;\ncreate trigger trg before insert on public.t for each row execute function f();\n'

# Round 4 (PR122-R4-A-01 to A-06): the exemption fails closed.
FULL="$DROP_F$CREATE_F$RP$GA$GU"
NO_DO='inside a DO block'
NO_SESSION='the file changes session settings'
NO_TXN='the file controls the transaction'
MISS_PUBLIC_RE='grant to public after the revoke undoes it'
# A-01: nothing is exempted inside a DO body (control flow decides what runs).
scan_case flag  'R4-01 DO body: re-create then return before the grants'  'do $d$ begin perform 1; drop function if exists public.f(int); create function public.f(a int) returns int language sql as $$ select 1 $$; if true then return; end if; revoke execute on function public.f(int) from public; grant execute on function public.f(int) to anon, authenticated; end $d$;\n' "$NO_DO"
scan_case flag  'R4-01 DO body: return before the re-create'               'do $d$ begin perform 1; drop function if exists public.f(int); if true then return; end if; create function public.f(a int) returns int language sql as $$ select 1 $$; end $d$;\n' "$NO_DO"
scan_case flag  'R4-01 DO body: restrictive policy dropped, create skipped' 'do $d$ begin perform 1; drop policy if exists deny_anon on public.t; if true then return; end if; create policy deny_anon on public.t as restrictive for all to anon using (false); end $d$;\n' "$NO_DO"
scan_case flag  'R4-01 DO body: a complete drop+create+grants pair is still not exempt' 'do $d$ begin drop function if exists public.f(int); create function public.f(a int) returns int language sql as $$ select 1 $$; revoke execute on function public.f(int) from public; grant execute on function public.f(int) to anon, authenticated; end $d$;\n' "$NO_DO"
scan_case flag  'R4-01 DO body with a string body'                         "do 'begin drop policy if exists p on public.t; create policy p on public.t for select using (true); end';\n"
# A-02: a file that changes search_path or the role gets no exemption.
scan_case flag  'R4-02 set search_path before the pair'                    "set search_path = porta_private, public;\n$FULL" "$NO_SESSION"
scan_case flag  'R4-02 set local search_path to'                           "set local search_path to porta_private;\n$FULL" "$NO_SESSION"
scan_case flag  'R4-02 set search_path after the pair'                     "${FULL}set search_path = porta_private;\n" "$NO_SESSION"
scan_case flag  'R4-02 set search_path, policy pair'                       'set search_path = porta_private;\ndrop policy if exists "p" on t;\ncreate policy "p" on public.t for select using (true);\n' "$NO_SESSION"
scan_case flag  'R4-02 set search_path, trigger pair'                      'set search_path = porta_private;\ndrop trigger if exists trg on t;\ncreate trigger trg before insert on public.t for each row execute function f();\n' "$NO_SESSION"
scan_case flag  'R4-02 set role around the grants'                         "$DROP_F${CREATE_F}set role anon;\n$RP$GA${GU}reset role;\n" "$NO_SESSION"
scan_case flag  'R4-02 set session authorization'                          "set session authorization anon;\n$FULL" "$NO_SESSION"
scan_case flag  'R4-02 reset all'                                          "${FULL}reset all;\n" "$NO_SESSION"
scan_case flag  'R4-02 set_config search_path'                             "select set_config('search_path', 'porta_private', false);\n$FULL" "$NO_SESSION"
scan_case flag  'R4-02 set search_path inside a DO block'                  "do \$d\$ begin set local search_path = porta_private; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R4-02 EXECUTE of set role in a DO block'                  "do \$d\$ begin execute 'set role anon'; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case clean 'R4-02 set search_path as a function attribute is not a session change' 'drop function if exists public.f();\ncreate function public.f() returns int language sql security definer set search_path = '"''"' as $$ select 1 $$;\nrevoke execute on function public.f() from public;\ngrant execute on function public.f() to anon;\nrevoke execute on function public.f() from authenticated;\n'
# A-03: the case of a quoted identifier is significant.
scan_case flag  'R4-03 grants on "F" do not count for f'                  "$DROP_F${CREATE_F}$(priv 'public."F"' int)"
scan_case flag  'R4-03 drop of "F" is not exempted by a create of f'       "drop function if exists public.\"F\"(int);\n$CREATE_F$RP$GA$GU"
scan_case flag  'R4-03 drop policy "Restrict" vs create policy restrict'   'drop policy if exists "Restrict" on public.t;\ncreate policy restrict on public.t for select using (true);\n'
scan_case flag  'R4-03 drop trigger on "T" vs create on t'                 'drop trigger if exists trg on public."T";\ncreate trigger trg before insert on public.t for each row execute function f();\n'
scan_case clean 'R4-03 quoted names that match exactly'                    "drop function if exists public.\"F\"(int);\ncreate function public.\"F\"(a int) returns int language sql as \$\$ select 1 \$\$;\n$(priv 'public."F"' int)"
scan_case clean 'R4-03 unquoted names are case-insensitive'                "drop function if exists public.F(int);\ncreate function PUBLIC.f(a int) returns int language sql as \$\$ select 1 \$\$;\n$RP$GA$GU"
# A-04: T array is T[]; an unrecognised multi-word type has no key.
scan_case flag  'R4-04 grants on f(bigint array) do not count for f(int array)' "drop function if exists public.f(int array);\ncreate function public.f(a int array) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'bigint array')"
scan_case flag  'R4-04 drop f(int array), create f(text array)'            "drop function if exists public.f(int array);\ncreate function public.f(a text array) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'text array')"
scan_case flag  'R4-04 unrecognised multi-word type has no key'            "drop function if exists public.f(interval day to second);\ncreate function public.f(a interval day to second) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'interval day to second')"
scan_case clean 'R4-04 int array, integer[] and int[] are one type'       "drop function if exists public.f(int array);\ncreate function public.f(a integer[]) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'int[]')"
scan_case clean 'R4-04 text array[3] is text[]'                            "drop function if exists public.f(text array[3]);\ncreate function public.f(a text[]) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'text array')"
# A-05: only the last statement about public counts.
scan_case flag  'R4-05 grant execute to public after the revoke'           "${FULL}grant execute on function public.f(int) to public;\n" "$MISS_PUBLIC_RE"
scan_case flag  'R4-05 grant all to public between the grants'             "$DROP_F$CREATE_F${RP}grant all on function public.f(int) to public;\n$GA$GU" "$MISS_PUBLIC_RE"
scan_case clean 'R4-05 grant to public, then revoke from public'          "$DROP_F${CREATE_F}grant execute on function public.f(int) to public;\n$RP$GA$GU"
# A-06: transaction control at the top level ends the one-unit assumption.
scan_case flag  'R4-06 commit between the drop and the create'             "${DROP_F}commit;\n$CREATE_F$RP$GA$GU" "$NO_TXN"
scan_case flag  'R4-06 begin at the top of the file'                       "begin;\n$FULL"
scan_case flag  'R4-06 rollback'                                           "${FULL}rollback;\n" "$NO_TXN"
scan_case flag  'R4-06 end'                                                "${FULL}end;\n" "$NO_TXN"

# Round 5 (PR122-R5-01 to R5-07): a file with any set/reset, set_config, odd DO body or stray transaction control gets no exemption.
NO_KEY='the scan cannot key'
# R5-01: any top-level set or reset turns the exemption off, except a few harmless parameters.
scan_case flag  'R5-01 set schema'                                         "set schema 'porta_private';\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 set local schema, policy pair'                      "set local schema 'porta_private';\ndrop policy if exists p on t;\ncreate policy p on public.t for select using (true);\n" "$NO_SESSION"
scan_case flag  'R5-01 set "search_path" quoted'                           "set \"search_path\" = porta_private;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 set "role" quoted'                                  "set \"role\" = 'anon';\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 set time zone is not on the allowlist'              "set time zone 'UTC';\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 set constraints'                                    "set constraints all deferred;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 reset statement_timeout (reset is never allowed)'   "reset statement_timeout;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 upper-case SET ROLE'                                "SET ROLE anon;\n$FULL" "$NO_SESSION"
scan_case clean 'R5-01 set statement_timeout is allowed'                   "set statement_timeout = 0;\n$FULL"
scan_case clean 'R5-01 set local lock_timeout to, quoted'                  "set local \"lock_timeout\" to '5s';\n$FULL"
scan_case clean 'R5-01 set client_min_messages and check_function_bodies'  "set client_min_messages = warning;\nset check_function_bodies = off;\nset idle_in_transaction_session_timeout = 0;\n$FULL"
scan_case flag  'R5-01 set_config with a concatenated name'                "select set_config('search_' || 'path', 'porta_private', false);\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 quoted set_config function name'                    "select pg_catalog.\"set_config\"('search_path', 'porta_private', false);\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 set_config inside a function body also counts'      "create function public.g() returns void language sql as \$\$ select set_config('app.x', '1', true) \$\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 update pg_settings'                                 "update pg_settings set setting = 'porta_private' where name = 'search_path';\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO: EXECUTE of format()'                            "do \$d\$ begin execute format('set %s %I', 'role', 'anon'); end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO: EXECUTE of a concatenation'                     "do \$d\$ begin execute 'set ' || 'role anon'; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO: EXECUTE of a dollar-quoted string'              "do \$d\$ begin execute \$b\$ select 1 \$b\$; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO: comment between set and the parameter'          "do \$d\$ begin set/**/search_path = porta_private; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO: line comment between set and the parameter'     "do \$d\$ begin set -- x\nsearch_path = porta_private; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO: a lone quote in a comment before SET SEARCH_PATH' "do \$d\$ begin -- say \"hi\nSET SEARCH_PATH = porta_private; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R5-01 DO string body with set role'                       "do 'begin set role anon; end';\n$FULL" "$NO_SESSION"
scan_case clean 'R5-01 DO that EXECUTEs one plain string and sets nothing' "do \$d\$ begin execute 'select 1'; end \$d\$;\n$FULL"
# R5-02: keywords are matched on fully lower-cased text, whatever stray quotes surround them.
scan_case flag  'R5-02 DROP POLICY in an EXECUTE string after a stray quote'  "do \$d\$ begin execute 'select ''\"''; DROP POLICY deny_anon ON public.t; select ''\"'''; end \$d\$;\n" 'drop'
scan_case flag  'R5-02 DROP TABLE in a DO string body after a stray quote'    "do 'begin raise notice ''\"''; DROP TABLE public.t; raise notice ''\"''; end';\n" 'drop'
scan_case flag  'R5-02 TRUNCATE after a stray quote in a string'              "do \$d\$ begin execute 'COMMENT ON TABLE t IS ''say \"hi''; TRUNCATE public.t; select ''\"'''; end \$d\$;\n" 'truncate'
scan_case flag  'R5-02 upper-case DELETE FROM between quotes'                 "do \$d\$ begin execute 'select ''\"''; DELETE FROM t; select ''\"'''; end \$d\$;\n" 'delete from'
# R5-03: begin first and commit last, together, is the house style and keeps the exemption.
scan_case clean 'R5-03 begin ... commit around the pair'                   "begin;\n${FULL}commit;\n"
scan_case clean 'R5-03 start transaction ... end'                          "start transaction;\n${FULL}end;\n"
scan_case clean 'R5-03 begin atomic function body is not transaction control' "create function public.g(a int) returns int language sql begin atomic select a; end;\n$FULL"
scan_case clean 'R5-03 begin atomic with two statements'                   "create function public.g(a int) returns int language sql begin atomic select 1; select a; end;\n$FULL"
scan_case flag  'R5-03 commit in the middle'                               "begin;\n${DROP_F}commit;\n$CREATE_F$RP$GA${GU}commit;\n" "$NO_TXN"
scan_case flag  'R5-03 commit without begin'                               "${FULL}commit;\n" "$NO_TXN"
scan_case flag  'R5-03 begin without commit'                               "begin;\n$FULL" "$NO_TXN"
scan_case flag  'R5-03 two begins'                                         "begin;\nbegin;\n${FULL}commit;\n" "$NO_TXN"
scan_case flag  'R5-03 commit and chain'                                   "begin;\n${FULL}commit and chain;\n" "$NO_TXN"
scan_case flag  'R5-03 savepoint and rollback to savepoint'                "begin;\nsavepoint s;\n${DROP_F}rollback to savepoint s;\n$CREATE_F$RP$GA${GU}commit;\n" "$NO_TXN"
# R5-05: a later grant or alter function the scan cannot key turns the exemption off for that function.
scan_case flag  'R5-05 grant to public without an argument list'           "${FULL}grant execute on function public.f to public;\n" "$NO_KEY"
scan_case flag  'R5-05 grant to public on all functions in the schema'     "${FULL}grant execute on all functions in schema public to public;\n" "$NO_KEY"
scan_case flag  'R5-05 grant to public inside a DO block'                  "${FULL}do \$d\$ begin grant execute on function public.f(int) to public; end \$d\$;\n" "$NO_KEY"
scan_case flag  'R5-05 alter function owner to anon'                       "${FULL}alter function public.f(int) owner to anon;\n" "$NO_KEY"
scan_case flag  'R5-05 alter function set search_path (same name)'         "${FULL}alter function public.f(int) set search_path = '';\n" "$NO_KEY"
scan_case flag  'R5-05 grant to anon without an argument list'             "${FULL}grant execute on function public.f to anon;\n" "$NO_KEY"
scan_case clean 'R5-05 grant on another function without an argument list' "${FULL}grant execute on function public.g to anon;\n"
scan_case clean 'R5-05 grant on all functions in another schema'           "${FULL}grant execute on all functions in schema audit to public;\n"
scan_case clean 'R5-05 alter function on another function'                 "${FULL}alter function public.g(int) owner to postgres;\n"
scan_case clean 'R5-05 alter function before the create does not count'    "${DROP_F}alter function public.f(int) owner to postgres;\n$CREATE_F$RP$GA$GU"
# R5-06: whitespace inside a quoted identifier is part of its name.
scan_case flag  'R5-06 drop "f  x" vs create "f x"'                        "drop function if exists public.\"f  x\"(int);\ncreate function public.\"f x\"(a int) returns int language sql as \$\$ select 1 \$\$;\n$(priv 'public."f x"' int)"
# R5-07: prepare transaction and commit/rollback in a DO body are transaction control.
scan_case flag  'R5-07 prepare transaction'                                "${DROP_F}prepare transaction 'x';\n$CREATE_F$RP$GA$GU" "$NO_TXN"
scan_case flag  'R5-07 DO body with commit between drop and create'        "${DROP_F}do \$d\$ begin commit; end \$d\$;\n$CREATE_F$RP$GA$GU" "$NO_TXN"
scan_case flag  'R5-07 DO body with rollback'                              "${FULL}do \$d\$ begin rollback; end \$d\$;\n" "$NO_TXN"

# Round 6 and issue #124 (PR122-R6-01 to R6-07, F27): spellings, EXECUTE literals, quoted identifiers, new patterns.
NO_U='U&'
# R6-01: another spelling of one type is the same type; a grant to public on a name the scan cannot match fails closed.
scan_case flag  'R6-01 grant to public on timestamp without time zone for f(timestamp)'  "drop function if exists public.f(timestamp);\ncreate function public.f(a timestamp) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'timestamp')grant execute on function public.f(timestamp without time zone) to public;\n" "$MISS_PUBLIC_RE"
scan_case flag  'R6-01 grant to public on f(double precision) for f(float)'               "drop function if exists public.f(float);\ncreate function public.f(a float) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'float')grant execute on function public.f(double precision) to public;\n" "$MISS_PUBLIC_RE"
scan_case flag  'R6-01 grant to public on f(public.mytype) for f(mytype)'                 "drop function if exists public.f(mytype);\ncreate function public.f(a mytype) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'mytype')grant execute on function public.f(public.mytype) to public;\n" "$MISS_PUBLIC_RE"
scan_case flag  'R6-01 grant to public on f(time without time zone) for f(time)'          "drop function if exists public.f(time);\ncreate function public.f(a time) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'time')grant execute on function public.f(time without time zone) to public;\n" "$MISS_PUBLIC_RE"
scan_case flag  'R6-01 grant to public on another spelling the scan does not know fails closed' "${FULL}grant execute on function public.f(some_other_type) to public;\n" "$NO_KEY"
scan_case flag  'R6-01 grant to public on f(float(24)) is not f(float)'                    "drop function if exists public.f(float);\ncreate function public.f(a float) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'float')grant execute on function public.f(float(24)) to public;\n" "$NO_KEY"
scan_case clean 'R6-01 timestamp and timestamp without time zone are one type'            "drop function if exists public.f(timestamp);\ncreate function public.f(a timestamp without time zone) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'timestamp')"
scan_case clean 'R6-01 float(24) is real, float(53) and float are double precision'       "drop function if exists public.f(real, float);\ncreate function public.f(a float(24), b float(53)) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'real, double precision')"
scan_case clean 'R6-01 public.mytype is mytype'                                            "drop function if exists public.f(public.mytype);\ncreate function public.f(a mytype) returns int language sql as \$\$ select 1 \$\$;\n$(priv public.f 'mytype')"
scan_case clean 'R6-01 grant to anon on another overload does not turn the exemption off' "${FULL}grant execute on function public.f(text) to anon;\n"
# R6-02: comments and quotes inside an EXECUTE literal; U&"..." names.
scan_case flag  'R6-02 EXECUTE of set/**/role'                             "do \$d\$ begin execute 'set/**/role anon'; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R6-02 EXECUTE of set"search_path"'                        "do \$d\$ begin execute 'set\"search_path\" = porta_private'; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R6-02 EXECUTE of set -- comment then search_path'         "do \$d\$ begin execute 'set -- x\nsearch_path = porta_private'; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R6-02 EXECUTE of set local /* c */ search_path'           "do \$d\$ begin execute 'set local /* c */ search_path = porta_private'; end \$d\$;\n$FULL" "$NO_SESSION"
scan_case flag  'R6-02 DO string body with set/**/role inside a literal'   "do 'begin execute ''set/**/role anon''; end';\n$FULL" "$NO_SESSION"
scan_case flag  'R6-02 U&"..." name hides which function is dropped'       "drop function if exists public.U&\"\\\\0066\"(int);\ncreate function public.f(a int) returns int language sql as \$\$ select 1 \$\$;\n$RP$GA$GU" "$NO_U"
scan_case flag  'R6-02 U&"..." name on a policy'                           "drop policy if exists U&\"\\\\0070\" on public.t;\ncreate policy p on public.t for select using (true);\n" "$NO_U"
# R6-03: a quoted identifier "begin atomic" is not a function body.
scan_case flag  'R6-03 "begin atomic" identifier does not hide a commit'   "${DROP_F}create function public.\"begin atomic\"(a int) returns int language sql as \$\$ select 1 \$\$;\ncommit;\n$CREATE_F$RP$GA$GU" "$NO_TXN"
scan_case flag  'R6-03 "begin atomic" as a table name does not hide a rollback' "create table \"begin atomic\" (a int);\n${FULL}rollback;\n" "$NO_TXN"
# R6-04: a quoted column in create trigger is not the table.
scan_case flag  'R6-04 update of "x on public.t" on public.u is a trigger on u' 'drop trigger if exists trg on public.t;\ncreate trigger trg before update of "x on public.t" on public.u for each row execute function f();\n'
scan_case clean 'R6-04 update of "x on y" on the same table keeps the exemption' 'drop trigger if exists trg on public.t;\ncreate trigger trg before update of "x on y" on public.t for each row execute function f();\n'
# R6-05: $ is an identifier character; non-ASCII letters too; standard_conforming_strings.
scan_case flag  'R6-05 a$$b$$ is an identifier, not a dollar quote'        'create table a$$b$$ (x int);\ndrop table t;\n' 'drop'
scan_case flag  'R6-05 a non-ASCII letter before $$ is part of the name'   'create table é$$x$$ (x int);\ndrop table t;\n' 'drop'
scan_case clean 'R6-05 a function body after a $-named table is still a body' 'create table a$b (x int);\ncreate function f() returns void language plpgsql as $$ begin truncate t; end $$;\n'
scan_case flag  'R6-05 alter database set standard_conforming_strings'    "alter database postgres set standard_conforming_strings = off;\n$FULL" "$NO_SESSION"
scan_case flag  'R6-05 set_config of standard_conforming_strings'          "select set_config('standard_conforming_strings', 'off', false);\n$FULL" "$NO_SESSION"
# R6-06: disabling a trigger or rule is flagged.
scan_case flag  'R6-06 disable trigger all'                                'alter table public.t disable trigger all;\n' 'disable trigger or rule'
scan_case flag  'R6-06 disable trigger by name'                            'alter table public.t disable trigger trg;\n' 'disable trigger or rule'
scan_case flag  'R6-06 disable rule'                                       'alter table public.t disable rule r;\n' 'disable trigger or rule'
scan_case flag  'R6-06 disable trigger, split over lines'                  'alter table public.t\n  disable\n  trigger trg;\n' 'disable trigger or rule'
scan_case flag  'R6-06 disable trigger in a DO block'                      'do $$ begin alter table public.t disable trigger all; end $$;\n' 'disable trigger or rule'
scan_case clean 'R6-06 enable trigger'                                     'alter table public.t enable trigger trg;\n'
scan_case clean 'R6-06 enable always trigger'                              'alter table public.t enable always trigger trg;\n'
scan_case clean 'R6-06 disable trigger in a string literal'                "comment on table public.t is 'do not alter table t disable trigger all';\n"
# R6-07: quoted identifiers are names, not keywords; an owner change to postgres is not a privilege change.
scan_case clean 'R6-07 create table "Drop Log"'                            'create table public."Drop Log" (a int);\n'
scan_case clean 'R6-07 table named "delete from"'                          'create table public."delete from" (a int);\n'
scan_case clean 'R6-07 column named "truncate"'                            'alter table public.t add column "truncate" int;\n'
scan_case clean 'R6-07 quoted "disable row level security" index name'     'create index "disable row level security" on public.t (a);\n'
scan_case flag  'R6-07 drop table with a quoted name is still a drop'      'drop table public."Drop Log";\n' 'drop'
scan_case flag  'R6-07 alter table drop column with quoted names'          'alter table "t" drop column "c";\n' 'drop'
scan_case flag  'R6-07 alter column "c" type with a quoted name'           'alter table "t" alter column "c" type text;\n' 'alter column type'
scan_case flag  'R6-07 a quoted name does not hide the keyword after it'   'create table "x" (a int); truncate "x";\n' 'truncate'
scan_case flag  'R6-07 stray quotes inside a DO string do not mask a drop' "do \$d\$ begin execute 'select ''\"''; drop table t; select ''\"'''; end \$d\$;\n" 'drop'
scan_case clean 'R6-07 alter function owner to postgres after the re-create' "${FULL}alter function public.f(int) owner to postgres;\n"
scan_case clean 'R6-07 alter function owner to "postgres" after the re-create' "${FULL}alter function public.f(int) owner to \"postgres\";\n"
scan_case flag  'R6-07 alter function owner to another role still turns it off' "${FULL}alter function public.f(int) owner to authenticated;\n" "$NO_KEY"
# F27: CASCADE on a policy or trigger drop is never exempted; RESTRICT is the default and is.
scan_case flag  'F27 drop policy ... cascade is flagged'                   'drop policy if exists "p" on public.t cascade;\ncreate policy "p" on public.t for select using (true);\n' 'drop'
scan_case flag  'F27 drop trigger ... cascade is flagged'                  'drop trigger if exists trg on public.t cascade;\ncreate trigger trg before insert on public.t for each row execute function f();\n' 'drop'
scan_case clean 'F27 drop policy ... restrict is the default'              'drop policy if exists "p" on public.t restrict;\ncreate policy "p" on public.t for select using (true);\n'
scan_case flag  'F27 quoted names: "P" dropped, p created'                 'drop policy if exists "P" on public.t;\ncreate policy p on public.t for select using (true);\n' 'drop'
scan_case flag  'F27 quoted schema: "Public".t is not public.t'            'drop policy if exists "p" on "Public".t;\ncreate policy "p" on public.t for select using (true);\n' 'drop'

# PR144-02: a " inside a dollar-quoted string must not pair with a later one and blank a destructive statement.
scan_case flag  'PR144-02 EXECUTE of a dollar-quoted drop between quote comments' "do \$\$ begin execute \$a\$/*\"*/ drop table public.t /*\"*/\$a\$; end \$\$;\n" 'drop'
scan_case flag  'PR144-02 EXECUTE of a dollar-quoted truncate between quote line comments' "do \$\$ begin execute \$sql\$ -- \"\n truncate public.t;\n -- \"\n\$sql\$; end \$\$;\n" 'truncate'
scan_case flag  'PR144-02 a quoted identifier before a dollar-quoted drop' "do \$\$ begin execute 'select 1'; execute \$a\$ select \"x\"; drop table public.t; select \"y\" \$a\$; end \$\$;\n" 'drop'
scan_case clean 'PR144-02 a dollar-quoted body with a quoted identifier is still a body' "create function public.f() returns void language plpgsql as \$b\$ begin delete from \"t\"; end \$b\$;\n"
# #271: TRUNCATE as the event of a CREATE TRIGGER removes nothing; a TRUNCATE statement stays flagged.
TG='create trigger g before truncate on public.t for each statement execute function f();\n'
scan_case clean '#271 before truncate trigger'                             "$TG"
scan_case clean '#271 the trigger of the activity log, over lines'          'create trigger access_events_guard_table\n  before truncate on public.access_events\n  for each statement execute function porta_private.access_events_guard();\n'
scan_case clean '#271 or replace, after, several events'                    'create or replace trigger g after insert or update of a, "b" or delete or truncate on public.t for each statement execute function f();\n'
scan_case clean '#271 quoted trigger name, comment before the event'        'CREATE TRIGGER "Guard" BEFORE /* x */ TRUNCATE ON public.t EXECUTE FUNCTION f();\n'
scan_case flag  '#271 truncate statement'                                   'truncate table public.t;\n' 'truncate'
scan_case flag  '#271 truncate after the trigger'                           "${TG}truncate public.t;\n" 'm.sql:2: truncate'
scan_case flag  '#271 truncate before the trigger'                          "truncate public.t;\n$TG" 'm.sql:1: truncate'
scan_case flag  '#271 truncate on the same line as the trigger'             'create trigger g before truncate on t execute function f(); truncate t;\n' 'truncate'
scan_case flag  '#271 truncate elsewhere in the trigger statement'          'create trigger g before truncate on t execute function f() truncate t;\n' 'truncate'
scan_case flag  '#271 drop in the trigger statement is still found'         'create trigger g before truncate on t execute function f() drop table t;\n' 'drop'
scan_case flag  '#271 truncate as a column name, not an event'              'create trigger g before update of truncate on public.t execute function f();\n' 'truncate'
scan_case flag  '#271 not a trigger statement'                              'create rule r as on insert to public.t do also truncate public.u;\n' 'truncate'
scan_case flag  '#271 trigger inside a DO block stays flagged'              "do \$\$ begin null; $TG end \$\$;\n" 'truncate'
scan_case flag  '#271 trigger text run by EXECUTE stays flagged'            "do \$\$ begin execute 'create trigger g before truncate on t execute function f()'; end \$\$;\n" 'truncate'
scan_case flag  '#271 truncate in a DO block next to a trigger'             "${TG}do \$\$ begin truncate public.t; end \$\$;\n" 'm.sql:2: truncate'

# PR144-05: the trigger regex must not backtrack exponentially on many quoted identifiers.
python3_big() { "$PY" -c "print('create trigger trg ' + '\"\"\"\" ' * 3000 + 'zzz')"; }
python3_big > "$T/big.sql"
rc=0; timeout 20 "$PY" "$SCAN" "$T/big.sql" >/dev/null 2>&1 || rc=$?
[ "$rc" != 124 ] && pass "scan: 3000 quoted identifiers in create trigger finish at once (PR144-05)" || fail "scan: 3000 quoted identifiers in create trigger do not finish (PR144-05)"

# PR144-V-01: masking runs before normalising, and a dollar-quote tag is any PostgreSQL accepts (case counts, non-ASCII, digits, underscore).
scan_case flag  'PR144-V-01 v01 upper-case dollar tag around a quote comment' "do \$\$ declare \"x\" text := ''; begin execute \$A\$/*\"*/ drop table public.t \$A\$ || \"x\"; end \$\$;\n" 'drop'
scan_case flag  'PR144-V-01 v02 non-ASCII dollar tag with a lone quote' "select \$é\$ \"\$é\$;\ndrop table public.t;\nselect \$é\$ \" \$é\$;\n" 'drop'
for tag in '$A$' '$é$' '$_a1$' '$a_1B$' '$Ünï$' '$x9$' '$ABC$' '$ж$' '$a$'; do
  scan_case flag  "PR144-V-01 EXECUTE of a drop inside a dollar-quoted string, tag $tag" "do \$\$ begin execute ${tag}/*\"*/ drop table public.t /*\"*/${tag}; end \$\$;\n" 'drop'
  scan_case flag  "PR144-V-01 line-comment quote around a truncate, tag $tag"           "do \$\$ begin execute ${tag} -- \"\n truncate public.t;\n -- \"\n${tag}; end \$\$;\n" 'truncate'
done
scan_case clean 'PR144-V-01 a body with a quoted identifier and an upper-case tag is still a body' "create function public.f() returns void language plpgsql as \$B\$ begin delete from \"t\"; end \$B\$;\n"

# PR144-V2-01: any non-ASCII character continues an identifier (PostgreSQL ident_cont), so a $ after one never opens a dollar quote.
scan_case flag  'PR144-V2-01 w17 non-ASCII tag after a euro-sign alias' "select 1 as €\$é\$;\ndrop table public.t;\nselect 1 as €\$é\$;\n" 'drop'
scan_case flag  'PR144-V2-01 w18 ASCII tag after a euro-sign alias' "select 1 as €\$a\$;\ndrop table public.t;\nselect 1 as €\$a\$;\n" 'drop'
scan_case flag  'PR144-V2-01 w20 non-ASCII tag after a decomposed e-acute alias' "select 1 as cafe\xcc\x81\$é\$;\ndrop table public.t;\nselect 1 as cafe\xcc\x81\$é\$;\n" 'drop'
scan_case flag  'PR144-V2-01 w21 non-ASCII tag after a middle dot' "select 1 as a·\$é\$;\ndrop table public.t;\nselect 1 as a·\$é\$;\n" 'drop'

# An unreadable or unterminated file must fail the scan (exit 2), never pass it.
printf "select 'open;\n" > "$T/bad.sql"
rc=0; "$PY" "$SCAN" "$T/bad.sql" >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] && pass "scan fails on an unterminated string" || fail "scan fails on an unterminated string (exit $rc)"
rc=0; "$PY" "$SCAN" "$T/missing.sql" >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] && pass "scan fails on a missing file" || fail "scan fails on a missing file (exit $rc)"

# ---------------------------------------------------------------- release check (F1)

R="$T/repo"
mkdir -p "$R" && cd "$R" || exit 1
git init -q --bare -b main origin.git
git clone -q origin.git work 2>/dev/null
cd work || exit 1
git config user.email t@example.invalid; git config user.name t
git symbolic-ref HEAD refs/heads/main
echo a > a; git add a; git commit -q -m a
git tag v1.0.0                                    # first-parent commit of main
git checkout -q -b side
echo s > s; git add s; git commit -q -m side
git tag v0.9.0                                    # commit of a merged side branch
git checkout -q main
git merge -q --no-ff side -m merge
git tag -a v1.1.0 -m annotated                    # annotated tag on the merge commit
git push -q origin main --tags 2>/dev/null

rcheck() { # <tag> <ref> [expect-sha]  -> exit code, output in $T/rc.out
  ( TAG="$1" GITHUB_REF="$2" EXPECT_SHA="${3:-}" GITHUB_OUTPUT="$T/gh-out" GITHUB_STEP_SUMMARY="$T/sum" \
      bash "$DEPLOY" release-check ) > "$T/rc.out" 2>&1
}
: > "$T/gh-out"
rcheck v1.0.0 refs/heads/main;      [ $? = 0 ] && grep -q "^sha=$(git rev-parse v1.0.0^{commit})$" "$T/gh-out" && pass "release check accepts a first-parent tag" || fail "release check accepts a first-parent tag"
rcheck v1.1.0 refs/heads/main;      [ $? = 0 ] && pass "release check accepts an annotated tag" || fail "release check accepts an annotated tag"
rcheck v0.9.0 refs/heads/main;      [ $? = 9 ] && pass "release check refuses a side-branch commit" || fail "release check refuses a side-branch commit"
rcheck v1.0.0 refs/heads/feature;   [ $? = 9 ] && pass "release check refuses a dispatch from another ref" || fail "release check refuses a dispatch from another ref"
rcheck v1.0.0 refs/tags/v1.0.0;     [ $? = 9 ] && pass "release check refuses a dispatch from a tag ref" || fail "release check refuses a dispatch from a tag ref"
rcheck v9.9.9 refs/heads/main;      [ $? = 9 ] && pass "release check refuses a missing tag" || fail "release check refuses a missing tag"
rcheck 'v1.0' refs/heads/main;      [ $? = 9 ] && pass "release check refuses a malformed tag" || fail "release check refuses a malformed tag"
rcheck 'main' refs/heads/main;      [ $? = 9 ] && pass "release check refuses a branch name" || fail "release check refuses a branch name"
rrecheck() { ( TAG="$1" GITHUB_REF=refs/heads/main EXPECT_SHA="${2:-}" GITHUB_OUTPUT="$T/gh-out" GITHUB_STEP_SUMMARY="$T/sum" bash "$DEPLOY" release-recheck ) > "$T/rc.out" 2>&1; }
rrecheck v1.0.0 "";                 [ $? != 0 ] && grep -q "EXPECT_SHA" "$T/rc.out" && pass "recheck refuses an empty EXPECT_SHA" || fail "recheck refuses an empty EXPECT_SHA"
approved="$(git rev-parse 'v1.0.0^{commit}')"
rcheck v1.0.0 refs/heads/main "$approved"; [ $? = 0 ] && pass "release check accepts an unmoved tag" || fail "release check accepts an unmoved tag"
rrecheck v1.0.0 "$approved";        [ $? = 0 ] && pass "recheck accepts the validated SHA" || fail "recheck accepts the validated SHA"
git tag -f v1.0.0 "$(git rev-parse 'v1.1.0^{commit}')" >/dev/null && git push -q -f origin v1.0.0 2>/dev/null
rcheck v1.0.0 refs/heads/main "$approved"; rc=$?
[ "$rc" = 9 ] && grep -q "Tag moved" "$T/rc.out" && pass "release check refuses a tag moved after validation" || fail "release check refuses a tag moved after validation (exit $rc)"
cd "$T" || exit 1

# ---------------------------------------------------------------- Edge Function names (F3)

REL="$T/release"
mkdir -p "$REL/supabase/functions/ai-draft" "$REL/supabase/functions/push_send" "$REL/supabase/functions/_shared"
fcheck() { # <FUNCTIONS value> -> exit code
  ( cd "$REL" && FUNCTIONS="$1" OUT_DIR="$T/fo" GITHUB_STEP_SUMMARY="$T/sum" bash "$DEPLOY" functions-check ) > "$T/f.out" 2>&1
}
fcheck '';                     [ $? = 0 ] && pass "functions: empty means none" || fail "functions: empty means none"
fcheck 'ai-draft';             [ $? = 0 ] && pass "functions: one name" || fail "functions: one name"
fcheck ' ai-draft , push_send ' ; [ $? = 0 ] && [ "$(cat "$T/fo/functions.txt")" = "$(printf 'ai-draft\npush_send')" ] && pass "functions: spaces are trimmed" || fail "functions: spaces are trimmed"
for bad in '--prune' '--no-verify-jwt' 'ai-draft,--prune' 'missing' 'ai-draft,,push_send' 'ai-draft,' 'AI-Draft' 'ai-draft,ai-draft' '../release' '_shared' 'ai draft' 'ai-draft;ls'; do
  fcheck "$bad"; [ $? = 10 ] && pass "functions: refuses '$bad'" || fail "functions: refuses '$bad'"
done

# "--" ends the options before the names, one deploy per name, nothing runs for a refused list.
mkdir -p "$T/bin"
cat > "$T/bin/supabase" <<'STUB'
#!/usr/bin/env bash
printf '%s ' "$@" >> "${STUB_LOG:?}"; echo >> "$STUB_LOG"
# a dump writes something into the file named after -f
while [ "$#" -gt 0 ]; do if [ "$1" = -f ]; then printf -- '-- dump of %s\ncreate table t (a int);\n' "$2" > "$2"; fi; shift; done
STUB
chmod +x "$T/bin/supabase"
mkdir -p "$T/oa" && : > "$T/oa/pending.txt"
run_apply() { ( cd "$REL" && PATH="$T/bin:$PATH" STUB_LOG="$T/stub.log" OUT_DIR="$T/oa" SUPABASE_PROJECT_REF=abcdefghijklmnopqrst FUNCTIONS="$1" GITHUB_STEP_SUMMARY="$T/sum" bash "$DEPLOY" functions ) > "$T/apply.out" 2>&1; }
: > "$T/stub.log"
run_apply 'ai-draft, push_send'
if [ $? = 0 ] && [ "$(cat "$T/stub.log")" = "$(printf 'functions deploy --remote=abcdefghijklmnopqrst --use-api --yes -- ai-draft \nfunctions deploy --remote=abcdefghijklmnopqrst --use-api --yes -- push_send ')" ] \
   && [ "$(cat "$T/oa/functions-result.txt")" = "$(printf 'ai-draft ok\npush_send ok')" ]; then pass "functions: deploys each name after --"; else fail "functions: deploys each name after --"; cat "$T/stub.log" "$T/apply.out"; fi
: > "$T/stub.log"
run_apply '--prune'
[ $? = 10 ] && [ ! -s "$T/stub.log" ] && pass "functions: a refused list runs nothing" || fail "functions: a refused list runs nothing"

# ---------------------------------------------------------------- password mask (F11)

mask_out() { ( cd "$REL" && PATH="$T/bin:$PATH" STUB_LOG="$T/stub.log" DB_URL="$1" OUT_DIR="$T/oa" FUNCTIONS= GITHUB_STEP_SUMMARY="$T/sum" bash "$DEPLOY" apply ) 2>&1; }
out="$(mask_out 'postgresql://u.ref:long%40password-123@host.example:5432/postgres?sslmode=require')"
[[ "$out" == *"::add-mask::long%40password-123"* && "$out" == *"::add-mask::long@password-123"* ]] && pass "mask: password and decoded password" || fail "mask: password and decoded password"
out="$(mask_out 'postgresql://postgres:postgres@127.0.0.1:54322/postgres')"
[[ "$out" != *"::add-mask::"* ]] && pass "mask: a short local password is not masked" || fail "mask: a short local password is not masked"

# ---------------------------------------------------------------- backup (F10)

run_backup() { ( cd "$REL" && PATH="$T/bin:$PATH" STUB_LOG="$T/stub.log" DB_URL='postgresql://u:pw@127.0.0.1:1/db' OUT_DIR="$T/ob" GITHUB_STEP_SUMMARY="$T/sum" BACKUP_PASSPHRASE="$1" bash "$DEPLOY" backup ) > "$T/backup.out" 2>&1; }
: > "$T/stub.log"
run_backup '';                  [ $? = 8 ] && [ ! -s "$T/stub.log" ] && pass "backup: refuses without a passphrase, before any dump" || fail "backup: refuses without a passphrase, before any dump"
run_backup 'too-short-passphrase'; [ $? = 8 ] && [ ! -s "$T/stub.log" ] && pass "backup: refuses a short passphrase" || fail "backup: refuses a short passphrase"
PASS='dummy-passphrase-for-the-simulation-0123456789'
run_backup "$PASS"
if [ $? = 0 ] && [ -s "$T/ob/schema.sql.enc" ] && [ -s "$T/ob/roles.sql.enc" ] && [ -s "$T/ob/data.sql.enc" ] && ! ls "$T"/ob/*.sql >/dev/null 2>&1; then pass "backup: encrypted files only, no plaintext left"; else fail "backup: encrypted files only, no plaintext left"; cat "$T/backup.out"; fi
good=1
for f in schema roles data; do
  want="$(grep " $f.sql\$" "$T/ob/backup.sha256" | cut -d' ' -f1)"
  got="$(openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass "pass:$PASS" -in "$T/ob/$f.sql.enc" | sha256sum | cut -d' ' -f1)"
  [ -n "$want" ] && [ "$want" = "$got" ] || good=0
done
[ "$good" = 1 ] && pass "backup: decrypt round trip matches the recorded hashes" || fail "backup: decrypt round trip matches the recorded hashes"
if openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass "pass:wrong-passphrase-wrong-passphrase-0000" -in "$T/ob/schema.sql.enc" 2>/dev/null | grep -q 'create table'; then
  fail "backup: a wrong passphrase must not decrypt"; else pass "backup: a wrong passphrase does not decrypt"; fi

# ---------------------------------------------------------------- plan and apply arguments, CR from psql (F24, L1)

# A psql that answers like the Windows build: every line ends in CR. The target has one applied migration.
cat > "$T/bin/psql" <<'STUB'
#!/usr/bin/env bash
q="${*: -1}"
case "$q" in
  *"count(*)"*) printf '1\r\n' ;;
  *) printf '20260101000000\r\n' ;;
esac
STUB
chmod +x "$T/bin/psql"
mkdir -p "$REL/supabase/migrations"
printf 'select 1;\n' > "$REL/supabase/migrations/20260101000000_a.sql"
printf 'select 2;\n' > "$REL/supabase/migrations/20260102000000_b.sql"
run_plan() { ( cd "$REL" && PATH="$T/bin:$PATH" STUB_LOG="$T/stub.log" DB_URL='postgresql://u:pw@127.0.0.1:1/db' OUT_DIR="$T/op" PYTHON="$PY" GITHUB_STEP_SUMMARY="$T/sum" bash "$DEPLOY" plan ) > "$T/plan.out" 2>&1; }
: > "$T/stub.log"
run_plan
rc=$?
if [ "$rc" = 0 ] && [ "$(cat "$T/op/applied.txt")" = 20260101000000 ] && [ "$(cat "$T/op/pending.txt")" = 20260102000000 ]; then
  pass "plan: psql output with CR is read as plain versions (L1)"; else fail "plan: psql output with CR is read as plain versions (L1) (exit $rc)"; cat "$T/plan.out"; fi
if grep -q -- 'db push --remote=postgresql://u:pw@127.0.0.1:1/db --dry-run --skip-vault' "$T/stub.log"; then pass "plan: the dry run skips Vault (F24)"; else fail "plan: the dry run skips Vault (F24)"; cat "$T/stub.log"; fi
mkdir -p "$T/oa2" && printf '20260102000000\n' > "$T/oa2/pending.txt"
: > "$T/stub.log"
( cd "$REL" && PATH="$T/bin:$PATH" STUB_LOG="$T/stub.log" DB_URL='postgresql://u:pw@127.0.0.1:1/db' OUT_DIR="$T/oa2" GITHUB_STEP_SUMMARY="$T/sum" bash "$DEPLOY" apply ) > "$T/apply.out" 2>&1
rc=$?
if [ "$rc" = 0 ] && grep -q -- 'db push --remote=postgresql://u:pw@127.0.0.1:1/db --yes --skip-vault' "$T/stub.log"; then pass "apply: db push skips Vault (F24)"; else fail "apply: db push skips Vault (F24) (exit $rc)"; cat "$T/stub.log" "$T/apply.out"; fi
rm -f "$T/bin/psql"

# F25: a line break in the function list is refused, never read as the end of the list.
fcheck $'ai-draft\npush_send';    [ $? = 10 ] && pass "functions: refuses a newline between names (F25)" || fail "functions: refuses a newline between names (F25)"
fcheck $'ai-draft\r\npush_send';  [ $? = 10 ] && pass "functions: refuses CR LF between names (F25)" || fail "functions: refuses CR LF between names (F25)"
fcheck $'ai-draft\n';             [ $? = 10 ] && pass "functions: refuses a trailing newline (F25)" || fail "functions: refuses a trailing newline (F25)"
fcheck $'ai-draft,\npush_send';   [ $? = 10 ] && pass "functions: refuses a comma then newline (F25)" || fail "functions: refuses a comma then newline (F25)"
fcheck $'\nai-draft';             [ $? = 10 ] && pass "functions: refuses a leading newline (F25)" || fail "functions: refuses a leading newline (F25)"
: > "$T/stub.log"
run_apply $'ai-draft\npush_send'; [ $? = 10 ] && [ ! -s "$T/stub.log" ] && pass "functions: a list with a newline deploys nothing (F25)" || fail "functions: a list with a newline deploys nothing (F25)"

# ---------------------------------------------------------------- log lint (F11)

if bash "$LINT" "$DEPLOY" "$HERE/../workflows/supabase-deploy.yml" "$HERE/setup-supabase-environments.ps1" 2>"$T/lint.err"; then pass "lint: deployment files are clean"; else fail "lint: deployment files are clean"; cat "$T/lint.err"; fi
# A pattern must be reported with exit 1; exit 2 means the lint itself broke and would hide every case (PR122-F27).
lint_bad() { local rc=0; printf '%s\n' "$2" > "$T/lint.txt"; bash "$LINT" "$T/lint.txt" >/dev/null 2>&1 || rc=$?; [ "$rc" = 1 ] && pass "lint catches: $1" || fail "lint catches: $1 (exit $rc)"; }
lint_bad 'set -x'                'set -x'
lint_bad 'set -euxo pipefail'    'set -euxo pipefail'
lint_bad 'set -o xtrace'         'set -o xtrace'
lint_bad 'set -e -x'             'set -e -x'
lint_bad 'set -eo xtrace'        'set -eo xtrace'
lint_bad 'set -o errexit -o xtrace' 'set -o errexit -o xtrace'
lint_bad 'bash -x'               '        run: bash -x .github/scripts/supabase-deploy.sh plan'
lint_bad 'bash -e -x'            'bash -e -x script.sh'
lint_bad 'bash -ex'              'sh -ex script.sh'
lint_bad 'shell: bash -x {0}'    '        shell: bash -x {0}'
lint_bad '--debug'               'supabase db push --debug'
lint_bad 'ACTIONS_STEP_DEBUG'    'ACTIONS_STEP_DEBUG: true'
lint_bad 'Set-PSDebug'           'Set-PSDebug -Trace 1'
lint_bad 'echo of DB_URL'        'echo "url $DB_URL"'
lint_bad 'printf of the token'   'printf "%s" "${SUPABASE_ACCESS_TOKEN}"'
bash "$LINT" "$T/no-such-file" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && pass "lint: a missing file is an error, not clean" || fail "lint: a missing file is an error, not clean (exit $rc)"
printf '%s\n' '# set -x would print everything' 'set +x' 'set -euo pipefail' 'bash .github/scripts/x.sh plan' > "$T/lint.txt"
bash "$LINT" "$T/lint.txt" >/dev/null 2>&1 && pass "lint: ignores comments and harmless lines" || fail "lint: ignores comments and harmless lines"

echo
if [ "$failures" = 0 ]; then echo "All unit cases passed."; else echo "$failures unit case(s) failed."; exit 1; fi
