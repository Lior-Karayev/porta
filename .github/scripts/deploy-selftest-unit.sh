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

# ---------------------------------------------------------------- log lint (F11)

if bash "$LINT" "$DEPLOY" "$HERE/../workflows/supabase-deploy.yml" "$HERE/setup-supabase-environments.ps1" 2>"$T/lint.err"; then pass "lint: deployment files are clean"; else fail "lint: deployment files are clean"; cat "$T/lint.err"; fi
lint_bad() { printf '%s\n' "$2" > "$T/lint.txt"; bash "$LINT" "$T/lint.txt" >/dev/null 2>&1 && fail "lint catches: $1" || pass "lint catches: $1"; }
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
