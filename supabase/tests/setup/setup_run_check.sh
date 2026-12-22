#!/usr/bin/env bash
# End-to-end check of the setup-run executor on the LOCAL stack (INF #185, F014-8 items 6 and 7): the fixtures in
# .github/scripts/setup-run-fixtures (outside supabase/tests: `supabase test db` runs every .sql file there) and every real run file in supabase/setup/runs are run the way the workflow runs them.
#
# It proves, with the two real login roles:
#   1. a routine file runs with porta_setup and a privileged one with porta_setup_admin; the ledger records both;
#   2. IDEMPOTENCE (F014-8 item 6): the same calls run a second time under another ledger key report ONLY 'unchanged',
#      and the verify block passes again;
#   3. a repeat of an applied file is a reported no-op (state applied), no second ledger row;
#   4. the database refuses a privileged file run with the routine credential (the classification bypass), whole run rolled
#      back, no ledger row;
#   5. a failing verify block rolls the run back and writes no ledger row;
#   6. a file outside the allowlist is refused BEFORE any connection (the URL used points nowhere);
#   7. the log shows no connection string and no password, and no argument value of a call.
#
# LOCAL STACK ONLY: refuses any host but 127.0.0.1 / localhost; gives the two roles throw-away passwords and puts them back
# to NOLOGIN (3 connections) at the end; removes the test communities, users and ledger rows it made. Real run files are
# executed against the local database too (their e-mail addresses are created as local test users first), so a
# local stack that ran them should be reset (`supabase db reset`) afterwards.
#
#   usage: supabase/tests/setup/setup_run_check.sh        (from the repository root, after `supabase db reset`)
#   env:   ADMIN_URL (default postgresql://postgres:postgres@127.0.0.1:54322/postgres)
# exit:  0 every assertion holds, 1 an assertion failed, 2 cannot run.
set -uo pipefail

ADMIN_URL="${ADMIN_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
case "$ADMIN_URL" in
  *@127.0.0.1:*|*@localhost:*) ;;
  *) echo "refused: this script runs against the local stack only" >&2; exit 2 ;;
esac
HOSTPART="${ADMIN_URL#*@}"
ROUTINE_URL="postgresql://porta_setup:local-setup-routine@${HOSTPART}"
ADMINROLE_URL="postgresql://porta_setup_admin:local-setup-admin@${HOSTPART}"

REPO="$(pwd)"
EXEC="$REPO/.github/scripts/setup-run-exec.sh"
PYSCRIPT="$REPO/.github/scripts/setup-run.py"
PY="${PYTHON:-python3}"
"$PY" -c 1 >/dev/null 2>&1 || PY=python
export PYTHON="$PY"
W="$(mktemp -d)"
mkdir -p "$W/supabase/setup/runs"
GIT="$(printf '2%.0s' $(seq 1 40))"
failures=0
rid=1000
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }
adm() { psql "$ADMIN_URL" -Atq -v ON_ERROR_STOP=1 -c "$1" | tr -d '\r'; }
cleanup() {
  adm "delete from porta_private.setup_runs where file like 'supabase/setup/runs/%'" >/dev/null 2>&1
  adm "delete from public.community_members where community_id in (select id from public.communities where name like 'CI %')" >/dev/null 2>&1
  adm "delete from public.gates where community_id in (select id from public.communities where name like 'CI %')" >/dev/null 2>&1
  adm "delete from public.communities where name like 'CI %'" >/dev/null 2>&1
  adm "delete from auth.users where email like '%@setup.test'" >/dev/null 2>&1
  adm "alter role porta_setup nologin password null connection limit 3" >/dev/null 2>&1
  adm "alter role porta_setup_admin nologin password null connection limit 3" >/dev/null 2>&1
  rm -rf "$W"
}
trap cleanup EXIT

adm "select 1 from pg_proc where proname = 'run_begin'" | grep -q 1 \
  || { echo "cannot run: the porta_setup functions are missing (supabase db reset)" >&2; exit 2; }
adm "alter role porta_setup login password 'local-setup-routine' connection limit 20" >/dev/null
adm "alter role porta_setup_admin login password 'local-setup-admin' connection limit 20" >/dev/null
adm "delete from porta_private.setup_runs where file like 'supabase/setup/runs/%'" >/dev/null

# exec <url> <file relative to $W> -> exit code of the executor; the log is $W/last.log, the outputs $W/last.out
exec_run() {
  rid=$((rid + 1))
  : > "$W/last.out"
  local want_sha want_class
  want_sha="$(sha256sum "$W/$2" | cut -d' ' -f1)"
  want_class="$( (cd "$W" && "$PY" -I "$PYSCRIPT" lint "$2" 2>/dev/null) | "$PY" -I -c 'import json,sys
try: print(json.load(sys.stdin)["class"])
except Exception: print("routine")' )"
  ( cd "$W" && DB_URL="$1" RUN_FILE="$2" GIT_SHA="$GIT" RUN_ID="$rid" LOG_FILE="$W/last.log" GITHUB_OUTPUT="$W/last.out" \
    GITHUB_STEP_SUMMARY="$W/last.summary" EXPECT_SHA256="${EXPECT_OVERRIDE_SHA:-$want_sha}" EXPECT_CLASS="${EXPECT_OVERRIDE_CLASS:-$want_class}" \
    bash "$EXEC" > "$W/last.stdout" 2>&1 )
  local rc=$?
  # PR202-03: every execution, whatever its result, is kept for the log checks at the end (the log, the stdout, the summary)
  { cat "$W/last.log" "$W/last.stdout" "$W/last.summary"; } >> "$W/alllogs.txt" 2>/dev/null
  return $rc
}
output() { sed -n "s/^$1=//p" "$W/last.out" | tail -n 1; }
seed_users() { # <file>: the e-mail addresses of the file exist as local test users
  while read -r email; do
    [ -n "$email" ] || continue
    # PR202-10: the value goes in as a psql variable, never into the SQL text
    psql "$ADMIN_URL" -Atq -v ON_ERROR_STOP=1 -v email="$email" >/dev/null <<'SQL'
insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token, email_change_token_new, email_change)
select '00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated', :'email', '', now(), '{}'::jsonb, '{"full_name": "CI User"}'::jsonb, now(), now(), '', '', '', ''
 where not exists (select 1 from auth.users where lower(email) = lower(:'email'));
SQL
  done < <(cd "$W" && "$PY" -I "$PYSCRIPT" emails "$1" | tr -d '\r')
}
second_pass() { # <url> <file>: same calls under another ledger key; every call must report unchanged
  local sha ledger
  sha="$(sha256sum "$W/$2" | cut -d' ' -f1)"
  ledger="$(printf '%s-second' "$sha" | sha256sum | cut -c1-64)"
  ( cd "$W" && "$PY" -I "$PYSCRIPT" sql "$2" "$sha" "$GIT" 9 "$ledger" ) > "$W/second.sql" || return 1
  psql "$1" -X -q -f "$W/second.sql" > "$W/second.out" 2>&1 || { cat "$W/second.out"; return 1; }
  grep -q '^STATE:run' "$W/second.out" || return 1
  ! grep -E '^[0-9]+ [a-z_]+: (created|updated)' "$W/second.out" >/dev/null && grep -qE '^[0-9]+ [a-z_]+: unchanged' "$W/second.out"
}
ledger_rows() { adm "select count(*) from porta_private.setup_runs where sha256 = '$1'"; }

put() { cp "$REPO/.github/scripts/setup-run-fixtures/$1" "$W/supabase/setup/runs/$2"; }
put routine.sql 20261230-routine.sql
put privileged.sql 20261230-privileged.sql
put bad-verify.sql 20261230-bad-verify.sql
for f in "$REPO"/supabase/setup/runs/*.sql; do [ -f "$f" ] && cp "$f" "$W/supabase/setup/runs/"; done
seed_users supabase/setup/runs/20261230-privileged.sql

# 1-3. a routine and a privileged file, idempotence, repeat ------------------------------------------------------------
run_and_prove() { # <file> <expected class>
  local f="$1" want="$2" url sha
  [ "$want" = privileged ] && url="$ADMINROLE_URL" || url="$ROUTINE_URL"
  seed_users "$f"
  if exec_run "$url" "$f"; then ok "$f: runs (class $want)"; else bad "$f: failed to run"; cat "$W/last.stdout"; return; fi
  sha="$(output sha256)"
  [ "$(output class)" = "$want" ] && ok "$f: classified $want" || bad "$f: classified '$(output class)', expected $want"
  [ "$(output state)" = run ] && ok "$f: state run" || bad "$f: state '$(output state)'"
  [ "$(ledger_rows "$sha")" = 1 ] && ok "$f: one ledger row" || bad "$f: ledger rows $(ledger_rows "$sha")"
  [ "$(adm "select privileged::text from porta_private.setup_runs where sha256 = '$sha'")" = "$([ "$want" = privileged ] && echo true || echo false)" ] \
    && ok "$f: the ledger records which role ran it" || bad "$f: the ledger has the wrong role flag"
  if second_pass "$url" "$f"; then ok "$f: second pass reports only unchanged, verify passes"; else bad "$f: the second pass changed something or failed"; fi
  exec_run "$url" "$f" && [ "$(output state)" = applied ] && ok "$f: a repeat of the applied file is a no-op" || bad "$f: the repeat was not a no-op"
  [ "$(ledger_rows "$sha")" = 1 ] && ok "$f: still one ledger row" || bad "$f: the repeat added a ledger row"
}
run_and_prove supabase/setup/runs/20261230-routine.sql routine
run_and_prove supabase/setup/runs/20261230-privileged.sql privileged
for f in "$REPO"/supabase/setup/runs/*.sql; do
  [ -f "$f" ] || continue
  rel="supabase/setup/runs/$(basename "$f")"
  class="$(cd "$W" && "$PY" -I "$PYSCRIPT" lint "$rel" | "$PY" -I -c 'import json,sys; print(json.load(sys.stdin)["class"])')"
  run_and_prove "$rel" "$class"
done

# 4. classification bypass: a privileged file with the routine credential --------------------------------------------------
cp "$W/supabase/setup/runs/20261230-privileged.sql" "$W/supabase/setup/runs/20261230-bypass.sql"
sed -i "s/CI Setup Community Two/CI Bypass Community/g" "$W/supabase/setup/runs/20261230-bypass.sql"
shab="$(sha256sum "$W/supabase/setup/runs/20261230-bypass.sql" | cut -d' ' -f1)"
if exec_run "$ROUTINE_URL" supabase/setup/runs/20261230-bypass.sql; then bad "bypass: the routine credential ran a privileged file"; else ok "bypass: the database refused the privileged call made with the routine credential"; fi
[ "$(adm "select count(*) from public.communities where name = 'CI Bypass Community'")" = 0 ] && ok "bypass: the whole run was rolled back" || bad "bypass: the run left a community"
[ "$(ledger_rows "$shab")" = 0 ] && ok "bypass: no ledger row" || bad "bypass: a ledger row was written"

# 5. a failing verify rolls back -----------------------------------------------------------------------------------------------
shv="$(sha256sum "$W/supabase/setup/runs/20261230-bad-verify.sql" | cut -d' ' -f1)"
if exec_run "$ROUTINE_URL" supabase/setup/runs/20261230-bad-verify.sql; then bad "verify: a failing verify block did not fail the run"; else ok "verify: a failing verify block fails the run"; fi
grep -q 'setup-verify-failed' "$W/last.log" && ok "verify: the log names setup-verify-failed" || bad "verify: no setup-verify-failed in the log"
[ "$(adm "select count(*) from public.communities where name = 'CI Rolled Back'")" = 0 ] && ok "verify: the calls before it were rolled back" || bad "verify: a community was left behind"
[ "$(ledger_rows "$shv")" = 0 ] && ok "verify: no ledger row" || bad "verify: a ledger row was written"

# 6. outside the allowlist: refused before any connection ------------------------------------------------------------------------
NOWHERE="postgresql://porta_setup:never@127.0.0.1:1/postgres"
lintcase() { # <name> <content>
  printf '%s' "$2" > "$W/supabase/setup/runs/20261231-lint.sql"
  if exec_run "$NOWHERE" supabase/setup/runs/20261231-lint.sql; then bad "lint: $1 was accepted"; return; fi
  grep -q 'allowlist check' "$W/last.stdout" && ok "lint: $1 is refused before any connection" || bad "lint: $1 failed for another reason: $(head -c 200 "$W/last.stdout")"
}
lintcase 'raw SQL' "drop table public.communities;
"
lintcase 'a file with no verify block' "select porta_setup.add_gate(p_community => 'C', p_gate => 'G');
"
lintcase 'a psql meta command' '\! echo hi
select porta_setup.add_gate(p_community => '"'C'"', p_gate => '"'G'"');
-- verify:
select porta_setup.verify_community(p_name => '"'C'"');
'
lintcase 'a call of a run function' "select porta_setup.run_finish();
-- verify:
select porta_setup.verify_community(p_name => 'C');
"
lintcase 'positional arguments' "select porta_setup.add_gate('C', 'G');
-- verify:
select porta_setup.verify_community(p_name => 'C');
"

# 7. the logs of EVERY execution above (the applying runs, the repeat, the bypass refusal, the failed verify, the lint refusals)
#    hold no connection string, no password and no argument value (PR202-03)
[ -s "$W/alllogs.txt" ] || bad "log: nothing was collected to check"
if grep -qiE 'postgres(ql)?://|local-setup-routine|local-setup-admin|password' "$W/alllogs.txt"; then bad "log: a connection string or a password appears"; else ok "log: no connection string and no password in any execution"; fi
if grep -qiE 'CI Setup Community|CI Gate|CI Bypass|CI Rolled Back|Never kept|Only gate|ci-admin@setup|ci-admin%40|Asia/Jerusalem' "$W/alllogs.txt"; then bad "log: an argument value appears in a log or a summary"; else ok "log: no argument value appears in any execution ($(grep -c '' "$W/alllogs.txt") lines checked)"; fi
grep -qE '^1 create_community: created' "$W/alllogs.txt" && ok "log: the checked logs include the routine run that applied calls (result lines present)" || bad "log: the routine applying run is not in the checked logs"
grep -qE '^[0-9]+ make_administrator: created' "$W/alllogs.txt" && ok "log: and the privileged run that applied calls" || bad "log: the privileged applying run is not in the checked logs"
BADURL="postgresql://porta_setup:wrong-password@${HOSTPART}"
exec_run "$BADURL" supabase/setup/runs/20261230-routine.sql >/dev/null 2>&1 && bad "a wrong password was accepted" || { grep -q 'wrong-password' "$W/last.log" "$W/last.stdout" && bad "log: the wrong password is printed" || ok "log: a failed login prints no password"; }

echo
if [ "$failures" = 0 ]; then echo "All setup run checks passed."; else echo "$failures setup run check(s) failed."; exit 1; fi
