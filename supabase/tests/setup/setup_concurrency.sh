#!/usr/bin/env bash
# Two-session proofs for the setup procedures and the run ledger (INF #185, F014-8 / SETUP_OPS_PROPOSAL section 8.7).
# pgTAP runs in one session (supabase/tests/database/96_porta_setup_test.sql); this script opens real parallel sessions
# with the two real login roles.
#
# It proves:
#   1. two or more concurrent executions of the same run file: exactly one runs, the others see the ledger row and report
#      "applied"; one ledger row, and the work happened once;
#   2. two concurrent deactivations of the last two active gates (routine role): exactly one succeeds, the other is refused
#      with setup-privileged-required, and one gate stays active (the row lock serialises them);
#   3. rollback: a run whose verify fails, and a run that makes a privileged call as the routine role, leave no row of the
#      calls before them and no ledger row;
#   4. the isolation precondition: REPEATABLE READ and SERIALIZABLE are refused (setup-isolation-invalid);
#   5. a repeated run of an applied file is a no-op (the ledger's unique key);
#   6. two DIFFERENT run files that make the same user active in two communities at the same moment: exactly one succeeds, the
#      other is refused with setup-member-elsewhere (the per-user lock; the one-active-membership rule, AC-10.7a).
#
# LOCAL STACK ONLY: it sets throw-away passwords on the two roles, uses them, and puts the roles back to NOLOGIN without a
# password when it ends. It refuses any database host but 127.0.0.1 or localhost.
#
#   usage: supabase/tests/setup/setup_concurrency.sh        (from the repository root, after `supabase db reset`)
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

T="$(mktemp -d)"
adm() { psql "$ADMIN_URL" -Atq -v ON_ERROR_STOP=1 -c "$1" | tr -d '\r'; }
cleanup() {
  adm "delete from porta_private.setup_runs where file like 'conc/%'" >/dev/null 2>&1
  adm "delete from public.community_members where community_id in (select id from public.communities where name like 'Conc %')" >/dev/null 2>&1
  adm "delete from public.gates where community_id in (select id from public.communities where name like 'Conc %')" >/dev/null 2>&1
  adm "delete from public.communities where name like 'Conc %'" >/dev/null 2>&1
  adm "alter role porta_setup nologin password null connection limit 3" >/dev/null 2>&1
  adm "alter role porta_setup_admin nologin password null connection limit 3" >/dev/null 2>&1
  rm -rf "$T"
}
trap cleanup EXIT
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }

adm "select 1 from pg_proc where proname = 'run_begin'" | grep -q 1 \
  || { echo "cannot run: the porta_setup functions are missing (supabase db reset)" >&2; exit 2; }
# the migration limits each role to 3 connections; this test needs 8 parallel sessions (put back to 3 at the end)
adm "alter role porta_setup login password 'local-setup-routine' connection limit 20" >/dev/null
adm "alter role porta_setup_admin login password 'local-setup-admin' connection limit 20" >/dev/null
adm "delete from porta_private.setup_runs where file like 'conc/%'" >/dev/null

SHA1="$(printf 'conc-run-1' | sha256sum | cut -c1-64)"
GIT="$(printf '1%.0s' $(seq 1 40))"

# 1. Concurrent executions of one file --------------------------------------------------------------------------------
for i in $(seq 1 8); do
  psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 -v sha="$SHA1" -v git="$GIT" -v rid="$i" > "$T/c1-$i.out" 2>&1 <<'SQL' &
begin;
select porta_setup.run_begin('conc/run-1.sql', :'sha', :'git', :'rid') as st \gset
select (:'st' = 'run') as go \gset
\if :go
  select porta_setup.run_call(1, 'create_community', porta_setup.create_community('Conc Community One', 'Asia/Jerusalem'));
  select pg_sleep(0.5);
  select porta_setup.run_call(2, 'add_gate', porta_setup.add_gate('Conc Community One', 'Conc Gate'));
  select porta_setup.run_finish();
\endif
commit;
select 'STATE:' || :'st';
SQL
done
wait
ran="$(grep -l 'STATE:run' "$T"/c1-*.out | wc -l | tr -d ' ')"
applied="$(grep -l 'STATE:applied' "$T"/c1-*.out | wc -l | tr -d ' ')"
rows="$(adm "select count(*) from porta_private.setup_runs where sha256 = '$SHA1'")"
comm="$(adm "select count(*) from public.communities where name = 'Conc Community One'")"
gates="$(adm "select count(*) from public.gates g join public.communities c on c.id = g.community_id where c.name = 'Conc Community One'")"
[ "$ran" = 1 ] && ok "8 concurrent executions of one file: exactly 1 ran" || bad "ran $ran, expected 1"
[ "$applied" = 7 ] && ok "the other 7 saw the ledger row and reported applied" || bad "applied $applied, expected 7"
[ "$rows" = 1 ] && ok "one ledger row" || bad "ledger rows $rows, expected 1"
[ "$comm" = 1 ] && [ "$gates" = 1 ] && ok "the work happened once (1 community, 1 gate)" || bad "community $comm, gates $gates"
grep -qi 'deadlock\|could not serialize\|duplicate key' "$T"/c1-*.out && bad "a session reported a deadlock, a serialisation failure or a duplicate key" || ok "no deadlock, no duplicate-key error"

# 5. A repeated run is a no-op ----------------------------------------------------------------------------------------
st="$(psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 -c "begin; select porta_setup.run_begin('conc/run-1.sql', '$SHA1', '$GIT', '99'); rollback;" | tr -d '\r' | head -1)"
[ "$st" = applied ] && ok "a repeated run of an applied file is a reported no-op" || bad "repeat gave '$st'"

# 2. Concurrent deactivations of the last two active gates -------------------------------------------------------------
psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
begin;
select porta_setup.run_begin('conc/setup-last.sql', repeat('b', 64), repeat('1', 40), '10');
select porta_setup.create_community('Conc Last Gate', 'Asia/Jerusalem');
select porta_setup.add_gate('Conc Last Gate', 'G1');
select porta_setup.add_gate('Conc Last Gate', 'G2');
select porta_setup.run_finish();
commit;
SQL
psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 > "$T/d-a.out" 2>&1 <<'SQL' &
begin;
select porta_setup.run_begin('conc/a.sql', repeat('c', 64), repeat('1', 40), '11');
select 'A:' || porta_setup.set_gate_active('Conc Last Gate', 'G1', false);
select pg_sleep(1.5);
select porta_setup.run_finish();
commit;
SQL
sleep 0.4
psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 > "$T/d-b.out" 2>&1 <<'SQL' &
begin;
select porta_setup.run_begin('conc/b.sql', repeat('d', 64), repeat('1', 40), '12');
select 'B:' || porta_setup.set_gate_active('Conc Last Gate', 'G2', false);
select porta_setup.run_finish();
commit;
SQL
wait
active="$(adm "select count(*) from public.gates g join public.communities c on c.id = g.community_id where c.name = 'Conc Last Gate' and g.is_active")"
okc="$(cat "$T"/d-a.out "$T"/d-b.out | grep -c '^[AB]:updated')"
refused="$(cat "$T"/d-a.out "$T"/d-b.out | grep -c 'setup-privileged-required')"
[ "$okc" = 1 ] && ok "of two concurrent deactivations of the last two gates exactly one succeeded" || bad "succeeded $okc, expected 1"
[ "$refused" = 1 ] && ok "the other was refused with setup-privileged-required" || bad "refused $refused, expected 1"
[ "$active" = 1 ] && ok "one gate stays active" || bad "$active gates active, expected 1"
# the privileged role may switch the last one off
gname="$(adm "select g.name from public.gates g join public.communities c on c.id = g.community_id where c.name = 'Conc Last Gate' and g.is_active")"
r="$(psql "$ADMINROLE_URL" -Atq -v ON_ERROR_STOP=1 2>&1 <<SQL | tr -d '\r' | grep -x 'updated\|.*ERROR.*\|.*setup-.*' | head -1
begin;
select porta_setup.run_begin('conc/c.sql', repeat('e', 64), repeat('1', 40), '13');
select porta_setup.set_gate_active('Conc Last Gate', '$gname', false);
select porta_setup.run_finish();
commit;
SQL
)"
[ "$r" = updated ] && ok "the privileged role switches the last active gate off" || bad "admin deactivation gave '$r'"

# 3. Rollback ---------------------------------------------------------------------------------------------------------
SHA2="$(printf 'conc-run-2' | sha256sum | cut -c1-64)"
psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 > "$T/r1.out" 2>&1 <<SQL
begin;
select porta_setup.run_begin('conc/run-2.sql', '$SHA2', '$GIT', '2');
select porta_setup.run_call(1, 'create_community', porta_setup.create_community('Conc Rolled Back', 'Asia/Jerusalem'));
select porta_setup.run_verify(2, 'verify_gate', porta_setup.verify_gate('Conc Rolled Back', 'No Such Gate', true));
select porta_setup.run_finish();
commit;
SQL
rc=$?
[ "$rc" != 0 ] && grep -q 'setup-verify-failed' "$T/r1.out" && ok "a failed verify stops the run (setup-verify-failed)" || bad "failed verify did not stop the run (exit $rc)"
[ "$(adm "select count(*) from public.communities where name = 'Conc Rolled Back'")" = 0 ] && ok "the community of the failed run was rolled back" || bad "the failed run left a community"
[ "$(adm "select count(*) from porta_private.setup_runs where sha256 = '$SHA2'")" = 0 ] && ok "and no ledger row was written" || bad "the failed run wrote a ledger row"

SHA3="$(printf 'conc-run-3' | sha256sum | cut -c1-64)"
psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 > "$T/r2.out" 2>&1 <<SQL
begin;
select porta_setup.run_begin('conc/run-3.sql', '$SHA3', '$GIT', '3');
select porta_setup.run_call(1, 'create_community', porta_setup.create_community('Conc Bypass', 'Asia/Jerusalem'));
select porta_setup.make_administrator('Conc Bypass', 'none@demo.porta.test');
select porta_setup.run_finish();
commit;
SQL
rc=$?
[ "$rc" != 0 ] && grep -q 'permission denied' "$T/r2.out" && ok "classification bypass: a privileged call in a routine run is refused by the database" || bad "a privileged call by the routine role was not refused (exit $rc)"
[ "$(adm "select count(*) from public.communities where name = 'Conc Bypass'")" = 0 ] && ok "and the whole run was rolled back" || bad "the bypass attempt left a community"
[ "$(adm "select count(*) from porta_private.setup_runs where sha256 = '$SHA3'")" = 0 ] && ok "and no ledger row was written" || bad "the bypass attempt wrote a ledger row"

# 4. Isolation precondition -------------------------------------------------------------------------------------------
for level in 'repeatable read' 'serializable'; do
  out="$(psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 2>&1 <<SQL
begin isolation level $level;
select porta_setup.add_gate('Conc Community One', 'Conc Gate');
commit;
SQL
)"
  case "$out" in *setup-isolation-invalid*) ok "$level is refused with setup-isolation-invalid" ;; *) bad "$level was not refused ($out)" ;; esac
done

# 6. One user, two communities, two files at the same moment ---------------------------------------------------------------------
psql "$ROUTINE_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
begin;
select porta_setup.run_begin('conc/setup-members.sql', repeat('f', 64), repeat('1', 40), '20');
select porta_setup.create_community('Conc Member X', 'Asia/Jerusalem');
select porta_setup.create_community('Conc Member Y', 'Asia/Jerusalem');
select porta_setup.run_finish();
commit;
SQL
for pair in "X:7" "Y:8"; do
  c="${pair%%:*}"; ch="${pair##*:}"
  psql "$ADMINROLE_URL" -Atq -v ON_ERROR_STOP=1 > "$T/m-$c.out" 2>&1 <<SQL &
begin;
select porta_setup.run_begin('conc/member-$c.sql', repeat('$ch', 64), repeat('1', 40), '3$([ "$c" = X ] && echo 1 || echo 2)');
select 'M$c:' || porta_setup.make_administrator('Conc Member $c', 'none@demo.porta.test');
select pg_sleep(1.5);
select porta_setup.run_finish();
commit;
SQL
  sleep 0.4
done
wait
won="$(cat "$T"/m-X.out "$T"/m-Y.out | grep -c '^M[XY]:created')"
lost="$(cat "$T"/m-X.out "$T"/m-Y.out | grep -c 'setup-member-elsewhere')"
active="$(adm "select count(*) from public.community_members m join public.communities c on c.id = m.community_id where c.name like 'Conc Member %' and m.status in ('PENDING', 'APPROVED')")"
[ "$won" = 1 ] && ok "two files, one user, two communities: exactly one make_administrator succeeded" || bad "succeeded $won, expected 1"
[ "$lost" = 1 ] && ok "the other was refused with setup-member-elsewhere" || bad "refused $lost, expected 1"
[ "$active" = 1 ] && ok "the user is active in exactly one community" || bad "the user is active in $active communities"

echo
if [ "$failures" = 0 ]; then echo "All setup concurrency checks passed."; else echo "$failures setup concurrency check(s) failed."; exit 1; fi
