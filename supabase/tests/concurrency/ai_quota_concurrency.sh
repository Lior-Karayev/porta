#!/usr/bin/env bash
# Concurrency check of public.ai_draft_authorize() (INF #112; D-71 SB-21; CONTRACTS.md section 11): many sessions at
# the same moment never exceed the per-user cap or the global cap, and the counters equal the successes. And of
# public.ai_note_provider_exhausted() (#70): reports that arrive together set the switch-off once.
# pgTAP runs in one session and cannot prove this; this script opens real parallel psql sessions.
#
# LOCAL STACK ONLY (it changes ai_settings and the usage tables and puts them back): the script refuses any
# database host but 127.0.0.1 or localhost. Needs the seed (demo accounts) and the Postgres of
# `supabase db start`; not part of `supabase test db`. CI runs it after that (.github/workflows/flutter-ci.yml).
#
#   usage: supabase/tests/concurrency/ai_quota_concurrency.sh        (from the repository root)
#   env:   DB_URL (default postgresql://postgres:postgres@127.0.0.1:54322/postgres), SESSIONS (default 40)
# exit:  0 every assertion holds, 1 an assertion failed, 2 cannot run (host refused, missing seed).
set -uo pipefail

DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
SESSIONS="${SESSIONS:-40}"
case "$DB_URL" in
  *@127.0.0.1:*|*@localhost:*) ;;
  *) echo "refused: this script runs against the local stack only" >&2; exit 2 ;;
esac

RESIDENT=5eed0003-0000-4000-8000-000000000001
ADMIN=5eed0003-0000-4000-8000-000000000002
T="$(mktemp -d)"
trap 'psql "$DB_URL" -Atq -c "update porta_private.ai_settings set user_daily_limit = 20, global_daily_limit = 200, ai_enabled = true, provider_paused_until = null; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global; drop trigger if exists zz_count_pause_writes on porta_private.ai_settings; drop function if exists porta_private.zz_count_pause_writes(); drop table if exists porta_private.zz_pause_writes" >/dev/null 2>&1; rm -rf "$T"' EXIT
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }
q() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c "$1"; }

[ "$(q "select count(*) from public.profiles where id in ('$RESIDENT', '$ADMIN')" 2>/dev/null | tr -d '\r')" = 2 ] \
  || { echo "cannot run: the demo accounts of the seed are missing (supabase db reset)" >&2; exit 2; }

# One session: a user calls the RPC as role authenticated; prints OK or the error code.
call_as() { # <user id> <out file>
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 <<SQL > "$2" 2>&1
begin;
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', '$1', 'role', 'authenticated')::text, true);
select public.ai_draft_authorize();
commit;
SQL
}

run_parallel() { # <user id> <count> <prefix>
  local i
  for i in $(seq 1 "$2"); do call_as "$1" "$T/$3-$i.out" & done
  wait
}
count() { grep -l -- "$2" "$T"/$1-*.out 2>/dev/null | wc -l | tr -d ' '; }

# Scenario 1: SESSIONS parallel calls of one user, user cap 20, global cap 200.
q "update porta_private.ai_settings set ai_enabled = true, user_daily_limit = 20, global_daily_limit = 200, provider_paused_until = null; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global" > /dev/null
run_parallel "$RESIDENT" "$SESSIONS" a
refused="$(count a 'AI_QUOTA_USER')"
used="$(q "select coalesce(sum(used), 0) from porta_private.ai_usage_daily where user_id = '$RESIDENT'" | tr -d '\r')"
[ "$used" = 20 ] && ok "one user, $SESSIONS parallel calls: the counter is exactly 20 (the cap)" || bad "one user, $SESSIONS parallel calls: the counter is $used, expected 20"
[ "$refused" = "$((SESSIONS - 20))" ] && ok "$refused calls were refused with AI_QUOTA_USER" || bad "refused with AI_QUOTA_USER: $refused, expected $((SESSIONS - 20))"
[ "$(q "select used from porta_private.ai_usage_global" | tr -d '\r')" = 20 ] && ok "the global counter equals the successes (20)" || bad "the global counter differs from the successes"

# Scenario 2: two users, user cap 20, global cap 30, SESSIONS calls each at once.
q "update porta_private.ai_settings set user_daily_limit = 20, global_daily_limit = 30; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global" > /dev/null
run_parallel "$RESIDENT" "$SESSIONS" b
run_parallel "$ADMIN" "$SESSIONS" c &
wait
g="$(q "select used from porta_private.ai_usage_global" | tr -d '\r')"
u="$(q "select coalesce(sum(used), 0) from porta_private.ai_usage_daily" | tr -d '\r')"
mx="$(q "select coalesce(max(used), 0) from porta_private.ai_usage_daily" | tr -d '\r')"
[ "$g" -le 30 ] && ok "two users in parallel: the global counter ($g) never exceeds 30" || bad "the global counter is $g, above 30"
[ "$g" = "$u" ] && ok "the global counter equals the sum of the user counters ($g)" || bad "global $g differs from the sum of the users $u"
[ "$mx" -le 20 ] && ok "no user counter exceeds 20 (max $mx)" || bad "a user counter is $mx, above 20"
[ "$g" = 30 ] && ok "the global cap was reached exactly (30)" || bad "the global cap was not reached exactly: $g"
[ "$(( $(count b 'AI_QUOTA_GLOBAL') + $(count c 'AI_QUOTA_GLOBAL') ))" -gt 0 ] && ok "some calls were refused with AI_QUOTA_GLOBAL" || bad "no call was refused with AI_QUOTA_GLOBAL"
deadlocks="$(grep -l -i 'deadlock' "$T"/*.out 2>/dev/null | wc -l | tr -d ' ')"
[ "$deadlocks" = 0 ] && ok "no deadlock" || bad "$deadlocks sessions reported a deadlock"

# Scenario 3: two users each consume a unit, then SESSIONS reports arrive while another session holds the settings
# row, so that all of them have read "no switch-off" before any of them can write. A temporary trigger counts writes.
q "update porta_private.ai_settings set global_daily_limit = 200; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global" > /dev/null
q "create table porta_private.zz_pause_writes (n int);
   create function porta_private.zz_count_pause_writes() returns trigger language plpgsql as
     'begin insert into porta_private.zz_pause_writes values (1); return null; end';
   create trigger zz_count_pause_writes after update on porta_private.ai_settings
     for each row execute function porta_private.zz_count_pause_writes()" > /dev/null
call_as "$RESIDENT" "$T/d-resident.out"
call_as "$ADMIN" "$T/d-admin.out"
report_as() { # <user id> <out file>
  local user="$1" out="$2"
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 <<SQL > "$out" 2>&1
begin;
set local role authenticated;
select set_config('request.jwt.claims', json_build_object('sub', '$user', 'role', 'authenticated')::text, true);
select public.ai_note_provider_exhausted();
commit;
SQL
}
q "begin; select 1 from porta_private.ai_settings for update; select pg_sleep(4); commit" > /dev/null &
sleep 1
for i in $(seq 1 "$SESSIONS"); do
  if [ $((i % 2)) = 0 ]; then report_as "$RESIDENT" "$T/e-$i.out" & else report_as "$ADMIN" "$T/e-$i.out" & fi
done
sleep 2
waiting="$(q "select count(*) from pg_catalog.pg_stat_activity where wait_event_type = 'Lock' and query like '%ai_note_provider_exhausted%'" | tr -d '\r')"
wait
writes="$(q "select count(*) from porta_private.zz_pause_writes" | tr -d '\r')"
[ "$waiting" -gt 1 ] && ok "$waiting reports were waiting for the settings row at the same moment" || bad "the reports did not overlap ($waiting waiting)"
[ "$writes" = 1 ] && ok "$SESSIONS parallel reports wrote the switch-off once" || bad "parallel reports wrote the settings $writes times, expected 1"
[ "$(count e 'ERROR')" = 0 ] && ok "no report failed" || bad "$(count e 'ERROR') reports failed"

echo
if [ "$failures" = 0 ]; then echo "All concurrency checks passed."; else echo "$failures concurrency check(s) failed."; exit 1; fi
