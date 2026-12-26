#!/usr/bin/env bash
# Two-session proofs for the activity log (P-F05.2 #92; AC-06.6, AC-06.8). pgTAP runs in one session and cannot
# show what happens between sessions; this script opens real parallel psql sessions.
#
# It proves:
#   1. 10 sessions that record the same request at once: one receipt, and 9 unique violations (23505);
#   2. 30 sessions that count one refused request each, for one invitation and minute: one row with count 30;
#   3. the same for invalid links, which all share one row;
#   4. a summary counted in a transaction that rolls back is not counted.
#
# The log refuses to delete an event younger than 12 months, so every event here is from 2020: the script can then
# remove its own rows (ids c92c0000-...) on exit without touching the guard.
#
# LOCAL STACK ONLY: refuses any database host but 127.0.0.1 or localhost. Not part of `supabase test db`; CI does not
# run it (a workflow change is reserved).
#
#   usage: supabase/tests/concurrency/access_events_concurrency.sh        (from the repository root)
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

USER_ID=c92c0000-0000-4000-8000-000000000001
COMMUNITY=c92c0000-0000-4000-8000-0000000000a0
GATE=c92c0000-0000-4000-8000-0000000000d0
PERMISSION=c92c0000-0000-4000-8000-0000000000c0
MINUTE='2020-01-01 10:00:00+00'

remove_rows() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL
begin;
delete from public.access_events where occurred_at = '$MINUTE' and (permission_id = '$PERMISSION' or permission_id is null);
delete from vault.secrets where id in (select secret_id from public.invitations where permission_id = '$PERMISSION');
delete from public.invitations where permission_id = '$PERMISSION';
delete from public.permissions where id = '$PERMISSION';
delete from public.gates where id = '$GATE';
delete from public.communities where id = '$COMMUNITY';
delete from auth.users where id = '$USER_ID';
commit;
SQL
}
cleanup() { remove_rows || echo "warning: the rows c92c0000-... were not removed" >&2; rm -rf "$T"; }

q "select 1 from pg_proc where proname = 'record_gate_receipt'" | grep -q 1 \
  || { echo "cannot run: record_gate_receipt() is missing (supabase db reset)" >&2; exit 2; }
trap cleanup EXIT
remove_rows
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL || { echo "cannot run: the fixtures failed" >&2; exit 2; }
insert into auth.users (id, aud, role, email, raw_user_meta_data)
values ('$USER_ID', 'authenticated', 'authenticated', 'activity-conc@example.test', '{"full_name": "Test User"}');
insert into public.communities (id, name, time_zone, join_code) values ('$COMMUNITY', 'Concurrency', 'UTC', 'ACTVCONC92');
insert into public.gates (id, community_id, name) values ('$GATE', '$COMMUNITY', 'North');
insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                max_openings, created_notify_on_entry, create_request_id)
values ('$PERMISSION', '$USER_ID', '$COMMUNITY', '$GATE', 'Test Guest', 'ONE_TIME', '$MINUTE', '2020-01-01 12:00:00+00',
        5, true, md5('access_events_concurrency'));
select porta_private.create_invitation('$PERMISSION');
SQL
INVITATION="$(q "select id from public.invitations where permission_id = '$PERMISSION'")"

# run_parallel N NAME SQL: N sessions, each with its own transaction that stays open for a moment, so they overlap.
run_parallel() {
  local i
  for i in $(seq 1 "$1"); do
    psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -v VERBOSITY=verbose > "$T/$2-$i.out" 2>&1 <<SQL &
begin;
$3
select pg_sleep(0.05);
commit;
SQL
  done
  wait
}

# 1. The same request, ten times at once (AC-06.6) -----------------------------------------------------------------
run_parallel 10 receipt "select porta_private.record_gate_receipt('$INVITATION', '$GATE', md5('conc'), 'WEB', 'GRANTED', null, 4, '$MINUTE');"
is "$(grep -l 'ERROR: *23505' "$T"/receipt-*.out | wc -l | tr -d ' ')" 9 "nine of ten identical requests get a unique violation"
is "$(q "select count(*) from public.access_events where invitation_id = '$INVITATION' and kind = 'RECEIPT'")" 1 "one receipt exists"

# 2. and 3. Thirty refused requests at once (AC-06.8) ----------------------------------------------------------------
run_parallel 30 known "select porta_private.record_rate_limit_summary('$INVITATION', 'WEB', '$MINUTE');"
is "$(q "select string_agg(attempt_count::text, ',') from public.access_events where invitation_id = '$INVITATION' and kind = 'RATE_LIMIT_SUMMARY'")" 30 \
  "30 refused requests of one invitation are one row with count 30"
run_parallel 30 invalid "select porta_private.record_rate_limit_summary(null, 'WEB', '$MINUTE');"
is "$(q "select string_agg(attempt_count::text, ',') from public.access_events where invitation_id is null and occurred_at = '$MINUTE'")" 30 \
  "30 invalid links are one row with count 30"
is "$(cat "$T"/known-*.out "$T"/invalid-*.out | grep -c ERROR)" 0 "no summary call failed (no deadlock, no lost insert)"

# 4. Rolled back ---------------------------------------------------------------------------------------------------
q "begin; select porta_private.record_rate_limit_summary('$INVITATION', 'WEB', '$MINUTE'); rollback;" >/dev/null
is "$(q "select attempt_count from public.access_events where invitation_id = '$INVITATION' and kind = 'RATE_LIMIT_SUMMARY'")" 30 \
  "a count that is rolled back is not counted"

[ "$failures" = 0 ] && echo "all assertions hold" || { echo "$failures assertion(s) failed"; exit 1; }
