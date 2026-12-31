#!/usr/bin/env bash
# Two-session proofs for suspend_permission, resume_permission and cancel_permission (P-F02.3 #60; AC-03.11). pgTAP
# runs in one session and cannot show what happens between sessions; this script opens real parallel psql sessions.
#
# It proves:
#   1. a cancel that comes during a suspend waits for it, and the end is CANCELLED;
#   2. a suspend that comes during a cancel waits for it, is refused, and the end is CANCELLED;
#   3. a suspend and a cancel sent at the same moment, 20 times: always CANCELLED at the end, no other failure than
#      permission-invalid-transition, and no deadlock;
#   4. a suspend that waited past the end of the permission is refused: the clock is read after the lock.
#
# LOCAL STACK ONLY: refuses any database host but 127.0.0.1 or localhost. Not part of `supabase test db`; CI does not
# run it (a workflow change is reserved). It removes its own rows (ids c6000000-...) on exit.
#
#   usage: supabase/tests/concurrency/permission_lifecycle_concurrency.sh        (from the repository root)
#   env:   DB_URL (default postgresql://postgres:postgres@127.0.0.1:54322/postgres)
# exit:  0 every assertion holds, 1 an assertion failed, 2 cannot run.
set -uo pipefail

DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
case "$DB_URL" in
  *@127.0.0.1:*|*@localhost:*) ;;
  *) echo "refused: this script runs against the local stack only" >&2; exit 2 ;;
esac

T="$(mktemp -d)"
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }
q() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c "$1" | tr -d '\r'; }
is() { [ "$1" = "$2" ] && ok "$3" || bad "$3: got '$1', expected '$2'"; }

USER_ID=c6000000-0000-4000-8000-000000000001
COMMUNITY=c6000000-0000-4000-8000-0000000000a0
GATE=c6000000-0000-4000-8000-0000000000d0

remove_rows() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL
begin;
delete from public.permissions where resident_id = '$USER_ID';
delete from auth.users where id = '$USER_ID';
delete from public.community_members where community_id = '$COMMUNITY';
delete from public.gates where id = '$GATE';
delete from public.communities where id = '$COMMUNITY';
commit;
SQL
}
cleanup() { remove_rows || echo "warning: the rows c6000000-... were not removed" >&2; rm -rf "$T"; }

[ "$(q "select count(*) from pg_proc where proname in ('suspend_permission', 'resume_permission', 'cancel_permission')")" = 3 ] \
  || { echo "cannot run: the lifecycle functions are missing (supabase db reset)" >&2; exit 2; }
trap cleanup EXIT
remove_rows
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL || { echo "cannot run: the fixtures failed" >&2; exit 2; }
insert into auth.users (id, aud, role, email, raw_user_meta_data)
values ('$USER_ID', 'authenticated', 'authenticated', 'lifecycle-conc@example.test', '{"full_name": "Test User"}');
insert into public.communities (id, name, time_zone, join_code) values ('$COMMUNITY', 'Concurrency', 'UTC', 'LIFECONC60');
insert into public.gates (id, community_id, name) values ('$GATE', '$COMMUNITY', 'North');
insert into public.community_members (community_id, user_id, role, status, decided_at)
values ('$COMMUNITY', '$USER_ID', 'RESIDENT', 'APPROVED', now());
update public.profiles set active_community_id = '$COMMUNITY' where id = '$USER_ID';
SQL

# add SECONDS: a new active permission that ends in SECONDS seconds. Prints its id.
add() {
  q "insert into public.permissions (resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
       max_openings, created_notify_on_entry, create_request_id)
     values ('$USER_ID', '$COMMUNITY', '$GATE', 'Noa', 'ONE_TIME', now() - interval '1 hour',
       now() + interval '$1 seconds', 2, true, md5(random()::text))
     returning id"
}
stored() { q "select stored_status from public.permissions where id = '$1'"; }

# act FILE ACTION PERMISSION [HOLD]: one session as the resident; the transaction stays open for HOLD seconds.
act() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 > "$T/$1.out" 2>&1 <<SQL
begin;
select set_config('request.jwt.claims', '{"sub": "$USER_ID", "role": "authenticated"}', true) \g /dev/null
set local role authenticated;
select public.$2_permission('$3') ->> 'status';
select pg_sleep(${4:-0}) \g /dev/null
commit;
SQL
}
# waits PERMISSION: whether a third session finds the row locked.
waits() {
  psql "$DB_URL" -Atq 2>&1 <<SQL | grep -c 'could not obtain lock'
select 1 from public.permissions where id = '$1' for no key update nowait;
SQL
}

# 1. A cancel during a suspend ---------------------------------------------------------------------------------
P="$(add 3600)"
act first suspend "$P" 1.5 & sleep 0.5
is "$(waits "$P")" 1 "the row is locked until the suspend ends"
act second cancel "$P"
wait
is "$(cat "$T/first.out")" SUSPENDED "the suspend that came first succeeds"
is "$(cat "$T/second.out")" CANCELLED "the cancel that waited for it succeeds"
is "$(stored "$P")" CANCELLED "and the end is CANCELLED"

# 2. A suspend during a cancel ---------------------------------------------------------------------------------
P="$(add 3600)"
act first cancel "$P" 1.5 & sleep 0.5
act second suspend "$P"
wait
is "$(grep -c 'permission-invalid-transition' "$T/second.out")" 1 "a suspend that waited for a cancel is refused"
is "$(stored "$P")" CANCELLED "and the end is CANCELLED"

# 3. Both at the same moment, 20 times -------------------------------------------------------------------------
ends=""
for i in $(seq 1 20); do
  P="$(add 3600)"
  act "s-$i" suspend "$P" & act "c-$i" cancel "$P" &
  wait
  ends="$ends$(stored "$P") "
done
is "$(printf '%s' "$ends" | tr ' ' '\n' | sort -u | tr -d '\n')" CANCELLED "20 races: the end is always CANCELLED"
is "$(cat "$T"/c-*.out | sort -u)" CANCELLED "20 races: every cancel succeeds"
is "$(cat "$T"/s-*.out | grep -v '^SUSPENDED$' | grep 'ERROR' | grep -vc 'permission-invalid-transition')" 0 \
  "20 races: a suspend succeeds or gets permission-invalid-transition"

# 4. The permission ends while a suspend waits -----------------------------------------------------------------
P="$(add 2)"
psql "$DB_URL" -Atq >/dev/null <<SQL &
begin;
select 1 from public.permissions where id = '$P' for update;
select pg_sleep(3);
commit;
SQL
sleep 0.5
act late suspend "$P"
wait
is "$(grep -c 'permission-invalid-transition' "$T/late.out")" 1 "a suspend that waited past the end is refused"
is "$(stored "$P")" ACTIVE "and nothing is stored"

[ "$failures" = 0 ] && echo "all assertions hold" || { echo "$failures assertion(s) failed"; exit 1; }
