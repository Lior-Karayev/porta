#!/usr/bin/env bash
# Two-session proofs for create_one_time_permission (P-F02.2 #86; AC-01.33). pgTAP runs in one session and cannot
# show what happens between sessions; this script opens real parallel psql sessions.
#
# It proves:
#   1. 10 identical requests at once: every one gets the same permission, and there is one permission, one
#      invitation and one secret;
#   2. two requests with one key and different values at once: one permission, and one permission-request-reused;
#   3. a gate cannot be turned off between the check and the end of a create: the change waits for the create;
#   4. a create that waits for a gate being turned off is refused.
#
# LOCAL STACK ONLY: refuses any database host but 127.0.0.1 or localhost. Not part of `supabase test db`; CI does not
# run it (a workflow change is reserved). It removes its own rows (ids c8600000-...) on exit.
#
#   usage: supabase/tests/concurrency/create_permission_concurrency.sh        (from the repository root)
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

USER_ID=c8600000-0000-4000-8000-000000000001
COMMUNITY=c8600000-0000-4000-8000-0000000000a0
GATE=c8600000-0000-4000-8000-0000000000d0
MINE="select id from public.permissions where resident_id = '$USER_ID'"

remove_rows() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL
begin;
delete from vault.secrets where id in (select secret_id from public.invitations where permission_id in ($MINE));
delete from public.invitations where permission_id in ($MINE);
delete from public.permissions where resident_id = '$USER_ID';
delete from auth.users where id = '$USER_ID';
delete from public.community_members where community_id = '$COMMUNITY';
delete from public.gates where id = '$GATE';
delete from public.communities where id = '$COMMUNITY';
commit;
SQL
}
cleanup() { remove_rows || echo "warning: the rows c8600000-... were not removed" >&2; rm -rf "$T"; }

q "select 1 from pg_proc where proname = 'create_one_time_permission'" | grep -q 1 \
  || { echo "cannot run: create_one_time_permission() is missing (supabase db reset)" >&2; exit 2; }
trap cleanup EXIT
remove_rows
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL || { echo "cannot run: the fixtures failed" >&2; exit 2; }
insert into auth.users (id, aud, role, email, raw_user_meta_data)
values ('$USER_ID', 'authenticated', 'authenticated', 'create-conc@example.test', '{"full_name": "Test User"}');
insert into public.communities (id, name, time_zone, join_code) values ('$COMMUNITY', 'Concurrency', 'UTC', 'CREACONC86');
insert into public.gates (id, community_id, name) values ('$GATE', '$COMMUNITY', 'North');
insert into public.community_members (community_id, user_id, role, status, decided_at)
values ('$COMMUNITY', '$USER_ID', 'RESIDENT', 'APPROVED', now());
update public.profiles set active_community_id = '$COMMUNITY' where id = '$USER_ID';
SQL
SECRETS_BEFORE="$(q "select count(*) from vault.secrets")"
FROM="$(q "select date_trunc('hour', now())")"

# create FILE KEY GUEST [HOLD]: one session as the resident; the transaction stays open for HOLD seconds.
create() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 > "$T/$1.out" 2>&1 <<SQL
begin;
select set_config('request.jwt.claims', '{"sub": "$USER_ID", "role": "authenticated"}', true) \g /dev/null
set local role authenticated;
select public.create_one_time_permission('$2', '$3', '$GATE', '$FROM', timestamptz '$FROM' + interval '4 hours',
  2, true, 'FORM', false) ->> 'id';
select pg_sleep(${4:-0.1}) \g /dev/null
commit;
SQL
}
key() { printf '%s' "$1" | md5sum | cut -c1-32; }

# 1. The same request, ten times at once -----------------------------------------------------------------------
for i in $(seq 1 10); do create "same-$i" "$(key same)" Noa & done
wait
is "$(cat "$T"/same-*.out | sort -u)" "$(q "$MINE")" "ten identical requests all get the one permission"
is "$(q "select count(*) from public.permissions where resident_id = '$USER_ID'")" 1 "one permission exists"
is "$(q "select count(*) from public.invitations where permission_id in ($MINE)")" 1 "one invitation exists"
is "$(($(q "select count(*) from vault.secrets") - SECRETS_BEFORE))" 1 "one secret was stored"

# 2. One key, two different requests ---------------------------------------------------------------------------
create "other-1" "$(key other)" Noa & create "other-2" "$(key other)" Dan &
wait
is "$(cat "$T"/other-*.out | grep -c 'permission-request-reused')" 1 "of two different requests with one key, one is refused"
is "$(q "select count(*) from public.permissions where resident_id = '$USER_ID' and create_request_id = '$(key other)'")" 1 \
  "and one permission exists"

# 3. The gate is turned off during a create --------------------------------------------------------------------
create "gate-1" "$(key gate-1)" Noa 1.5 &
sleep 0.5
WAITED="$(psql "$DB_URL" -Atq 2>&1 <<SQL
set lock_timeout = '200ms';
update public.gates set is_active = false where id = '$GATE';
SQL
)"
wait
case "$WAITED" in *"lock timeout"*) ok "turning the gate off waits for a running create" ;;
  *) bad "turning the gate off did not wait: '$WAITED'" ;; esac

# 4. A create during the change --------------------------------------------------------------------------------
psql "$DB_URL" -Atq >/dev/null <<SQL &
begin;
update public.gates set is_active = false where id = '$GATE';
select pg_sleep(1);
commit;
SQL
sleep 0.4
create "gate-2" "$(key gate-2)" Noa
wait
is "$(grep -c 'permission-invalid' "$T/gate-2.out")" 1 "a create that waited for the gate to be turned off is refused"

[ "$failures" = 0 ] && echo "all assertions hold" || { echo "$failures assertion(s) failed"; exit 1; }
