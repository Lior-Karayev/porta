#!/usr/bin/env bash
# Parallel proofs for the phones of the entry push (P-F05.3 #65). pgTAP runs in one session and passes also without
# the row lock of register_device(); this script opens real parallel psql sessions.
#
# It proves:
#   1. 30 phones that one resident registers at once leave exactly 10 rows;
#   2. one phone that 10 residents register at once is one row;
#   3. every one of these calls ran and succeeded, so a call that never started cannot pass unnoticed.
#
# LOCAL STACK ONLY: refuses any database host but 127.0.0.1 or localhost. Not part of `supabase test db`; CI does not
# run it (a workflow change is reserved). Its rows (ids c65d0000-...) are removed on exit.
#
#   usage: supabase/tests/concurrency/push_devices_concurrency.sh        (from the repository root)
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
user() { printf 'c65d0000-0000-4000-8000-0000000000%02d' "$1"; }

COMMUNITY=c65d0000-0000-4000-8000-0000000000a0

# The phones and the memberships go with the users (cascade).
remove_rows() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL
begin;
delete from auth.users where id::text like 'c65d0000-%';
delete from public.communities where id = '$COMMUNITY';
commit;
SQL
}
cleanup() { remove_rows || echo "warning: the rows c65d0000-... were not removed" >&2; rm -rf "$T"; }

q "select 1 from pg_proc where proname = 'register_device'" | grep -q 1 \
  || { echo "cannot run: register_device() is missing (supabase db reset)" >&2; exit 2; }
trap cleanup EXIT
remove_rows
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL || { echo "cannot run: the fixtures failed" >&2; exit 2; }
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select ('c65d0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'authenticated', 'authenticated',
       'push-conc-' || n || '@example.test', '{"full_name": "Test User"}'
  from generate_series(1, 10) n;
insert into public.communities (id, name, time_zone, join_code) values ('$COMMUNITY', 'Push concurrency', 'UTC', 'PUSHCONC65');
insert into public.community_members (community_id, user_id, role, status, decided_at)
select '$COMMUNITY', id, 'RESIDENT', 'APPROVED', now() from auth.users where id::text like 'c65d0000-%';
update public.profiles set active_community_id = '$COMMUNITY' where id::text like 'c65d0000-%';
SQL

# register NAME USER PHONE: one session in the background; its transaction stays open for a moment, so they overlap.
register() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 > "$T/$1.out" 2>&1 <<SQL &
begin;
select set_config('request.jwt.claims', '{"sub": "$(user "$2")", "role": "authenticated"}', true);
select public.register_device('$3', 'ANDROID');
select pg_sleep(0.05);
commit;
SQL
  pids+=($!)
}

# succeeded: waits for the calls started since the last time and counts in done_calls those that ended with exit code 0.
succeeded() {
  done_calls=0
  for pid in "${pids[@]}"; do wait "$pid" && done_calls=$((done_calls + 1)); done
  pids=()
}
pids=()

# 1. One resident, 30 phones ---------------------------------------------------------------------------------------
for i in $(seq 1 30); do register "many-$i" 1 "c65d-phone-$i"; done
succeeded
is "$done_calls" 30 "all 30 calls ran and succeeded"
is "$(q "select count(*) from public.device_tokens where user_id = '$(user 1)'")" 10 "30 phones at once leave 10 rows"

# 2. Ten residents, one phone --------------------------------------------------------------------------------------
for i in $(seq 1 10); do register "same-$i" "$i" "c65d-shared"; done
succeeded
is "$done_calls" 10 "all 10 calls ran and succeeded"
is "$(q "select count(*) from public.device_tokens where push_token = 'c65d-shared'")" 1 "one phone of ten residents is one row"

[ "$failures" = 0 ] && echo "all assertions hold" || { echo "$failures assertion(s) failed"; exit 1; }
