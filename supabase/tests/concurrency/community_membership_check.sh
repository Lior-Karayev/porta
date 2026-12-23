#!/usr/bin/env bash
# API-path and two-session proofs for community membership (P-F01.3 #56; CONTRACTS.md 14.6; proposal section 10
# tests 4, 5 and 7). `supabase test db` logs in as postgres in one session, so pgTAP
# (95_community_membership_test.sql) sees the script path only. This script also logs in as authenticator, the role
# PostgREST logs in as, so session_user is 'authenticator' and the transition trigger takes the API path.
#
# It proves:
#   1. API path: the trigger refuses every move that is not a resident's open request or a decision, also when the
#      write comes from inside a SECURITY DEFINER function (a future RPC with a mistake); the same writes that are
#      allowed to the setup scripts are accepted on the script path;
#   2. API path: join_community and decide_member work there;
#   3. two sessions: two administrators deciding one request, two joins by one user, and a decision against a cancel
#      each have one winner, and two tries at the same moment cannot both pass the join-code limit (AC-10.10).
#
# The clients have no table privilege, so for 1 it creates the throwaway schema p56_harness with one SECURITY DEFINER
# function of fixed statements. That schema and every row it writes (ids c56c0000-...) are removed on exit.
#
# LOCAL STACK ONLY: refuses any database host but 127.0.0.1 or localhost. Not part of `supabase test db`; CI runs it
# only once .github/workflows/flutter-ci.yml names it.
#
#   usage: supabase/tests/concurrency/community_membership_check.sh        (from the repository root)
#   env:   DB_URL   (default postgresql://postgres:postgres@127.0.0.1:54322/postgres)
#          AUTH_URL (default: DB_URL with the user authenticator)
# exit:  0 every assertion holds, 1 an assertion failed, 2 cannot run.
set -uo pipefail

DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
AUTH_URL="${AUTH_URL:-${DB_URL/\/\/postgres:/\/\/authenticator:}}"
for url in "$DB_URL" "$AUTH_URL"; do
  case "$url" in
    *@127.0.0.1:*|*@localhost:*) ;;
    *) echo "refused: this script runs against the local stack only" >&2; exit 2 ;;
  esac
done

T="$(mktemp -d)"
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }
q() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c "$1" | tr -d '\r'; }
now_ms() { echo $(( $(date +%s%N) / 1000000 )); }

u() { printf 'c56c0000-0000-4000-8000-0000000000%02d' "$1"; }
C1=c56c0000-0000-4000-8000-0000000000c1
C2=c56c0000-0000-4000-8000-0000000000c2

remove_rows() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
set client_min_messages = warning;
drop schema if exists p56_harness cascade;
delete from porta_private.rate_limit_buckets where scope = 'join_code' and subject like 'c56c0000-%';
delete from public.community_members where user_id::text like 'c56c0000-%';
delete from auth.users where id::text like 'c56c0000-%';
delete from public.communities where id::text like 'c56c0000-%';
SQL
}
cleanup() { remove_rows 2>/dev/null; rm -rf "$T"; }

q "select 1 from pg_proc where proname = 'join_community'" | grep -q 1 \
  || { echo "cannot run: the membership functions are missing (supabase db reset)" >&2; exit 2; }
psql "$AUTH_URL" -Atq -c "select 1" >/dev/null 2>&1 \
  || { echo "cannot run: cannot log in as authenticator" >&2; exit 2; }
trap cleanup EXIT
remove_rows || { echo "cannot run: old harness rows could not be removed" >&2; exit 2; }

# Fixtures: 01 and 02 administrators, 03 approved, 04 rejected, 05 pending, 06 and 07 nobody, 08-13 for the races.
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<SQL || { echo "cannot run: the fixtures failed" >&2; exit 2; }
insert into auth.users (id, aud, role, email, raw_user_meta_data)
select ('c56c0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'authenticated', 'authenticated',
       'h' || n || '@p56h.example.test', jsonb_build_object('full_name', 'Harness ' || n)
  from generate_series(1, 13) n;
insert into public.communities (id, name, time_zone, join_code) values
  ('$C1', 'P56 Harness A', 'UTC', 'HARNESS56A'),
  ('$C2', 'P56 Harness B', 'UTC', 'HARNESS56B');
insert into public.community_members (community_id, user_id, role, status, decided_by, decided_at) values
  ('$C1', '$(u 1)', 'ADMIN', 'APPROVED', null, now()),
  ('$C1', '$(u 2)', 'ADMIN', 'APPROVED', null, now()),
  ('$C1', '$(u 3)', 'RESIDENT', 'APPROVED', '$(u 1)', now()),
  ('$C1', '$(u 4)', 'RESIDENT', 'REJECTED', '$(u 1)', now()),
  ('$C1', '$(u 5)', 'RESIDENT', 'PENDING', null, null),
  ('$C1', '$(u 8)', 'RESIDENT', 'PENDING', null, null),
  ('$C1', '$(u 9)', 'RESIDENT', 'PENDING', null, null),
  ('$C1', '$(u 12)', 'RESIDENT', 'PENDING', null, null),
  ('$C1', '$(u 13)', 'RESIDENT', 'PENDING', null, null);
update public.profiles set active_community_id = '$C1'
 where id in ('$(u 1)', '$(u 2)', '$(u 12)', '$(u 13)');

create schema p56_harness;
grant usage on schema p56_harness to authenticated;
create function p56_harness.write(p_case text) returns void language plpgsql security definer set search_path = '' as \$\$
begin
  case p_case
    when 'insert_pending' then
      insert into public.community_members (community_id, user_id, role, status) values ('$C1', '$(u 6)', 'RESIDENT', 'PENDING');
    when 'insert_admin' then
      insert into public.community_members (community_id, user_id, role, status) values ('$C1', '$(u 6)', 'ADMIN', 'PENDING');
    when 'insert_approved' then
      insert into public.community_members (community_id, user_id, role, status, decided_by, decided_at)
      values ('$C1', '$(u 6)', 'RESIDENT', 'APPROVED', '$(u 1)', pg_catalog.now());
    when 'approved_to_pending' then
      update public.community_members set status = 'PENDING', decided_by = null, decided_at = null where user_id = '$(u 3)';
    when 'approved_to_rejected' then
      update public.community_members set status = 'REJECTED' where user_id = '$(u 3)';
    when 'approved_to_removed' then
      update public.community_members set status = 'REMOVED' where user_id = '$(u 3)';
    when 'rejected_to_approved' then
      update public.community_members set status = 'APPROVED' where user_id = '$(u 4)';
    when 'unnamed_approval' then
      update public.community_members set status = 'APPROVED', decided_at = pg_catalog.now() where user_id = '$(u 5)';
    when 'change_role' then
      update public.community_members set role = 'ADMIN' where user_id = '$(u 3)';
    when 'change_community' then
      update public.community_members set community_id = '$C2' where user_id = '$(u 4)';
    when 'change_user' then
      update public.community_members set user_id = '$(u 6)' where user_id = '$(u 4)';
    when 'rewrite_decided_by' then
      update public.community_members set decided_by = '$(u 2)' where user_id = '$(u 3)';
    when 'rewrite_decided_at' then
      update public.community_members set decided_at = decided_at - interval '1 day' where user_id = '$(u 3)';
    when 'rewrite_requested_at' then
      update public.community_members set requested_at = requested_at - interval '1 day' where user_id = '$(u 3)';
    when 'clear_decided_by' then
      update public.community_members set decided_by = null where user_id = '$(u 3)';
  end case;
end;
\$\$;
revoke all on function p56_harness.write(text) from public;
grant execute on function p56_harness.write(text) to authenticated;
SQL

# One transaction as the app's login: <user number> <sql> <commit|rollback> [seconds to hold it open]
api() {
  psql "$AUTH_URL" -Atq -v ON_ERROR_STOP=1 2>&1 <<SQL | tr -d '\r'
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"$(u "$1")","role":"authenticated"}';
$2;
$([ -n "${4:-}" ] && echo "do 'begin perform pg_sleep($4); end';")
$3;
SQL
}
# The same write on the script path (login postgres), rolled back.
script() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 2>&1 -c "begin; select p56_harness.write('$1'); rollback;" | tr -d '\r'; }

# 1. The trigger on the API path ------------------------------------------------------------------------------------
who="$(api 1 "select session_user || '/' || current_user" rollback)"
[ "$who" = authenticator/authenticated ] && ok "the session is authenticator, switched to authenticated" || bad "unexpected session: $who"

for c in insert_admin insert_approved approved_to_pending approved_to_rejected approved_to_removed \
         rejected_to_approved unnamed_approval change_role change_community change_user \
         rewrite_decided_by rewrite_decided_at rewrite_requested_at; do
  out="$(api 1 "select p56_harness.write('$c')" rollback)"
  case "$out" in *permission-not-allowed*) ok "API path refuses $c" ;; *) bad "API path did not refuse $c: ${out:-accepted}" ;; esac
done
for c in insert_pending clear_decided_by; do
  out="$(api 1 "select p56_harness.write('$c')" rollback)"
  [ -z "$out" ] && ok "API path accepts $c" || bad "API path refused $c: $out"
done
for c in insert_admin insert_approved approved_to_removed change_role rewrite_decided_by rewrite_decided_at rewrite_requested_at; do
  out="$(script "$c")"
  [ -z "$out" ] && ok "script path accepts $c" || bad "script path refused $c: $out"
done
for c in approved_to_pending approved_to_rejected rejected_to_approved unnamed_approval change_community change_user; do
  out="$(script "$c")"
  case "$out" in *permission-not-allowed*) ok "script path refuses $c" ;; *) bad "script path did not refuse $c: ${out:-accepted}" ;; esac
done

# 2. The real functions on the API path -----------------------------------------------------------------------------
out="$(api 7 "select result, membership_status from public.join_community('harness56a')" commit)"
[ "$out" = 'JOINED|PENDING' ] && ok "join_community opens a request" || bad "join_community: $out"
out="$(api 1 "select membership_status, decided_by from public.decide_member('$(u 7)', 'REJECTED')" commit)"
[ "$out" = "REJECTED|$(u 1)" ] && ok "decide_member rejects it" || bad "decide_member: $out"
out="$(api 7 "select result, membership_status from public.join_community('HARNESS56A')" commit)"
[ "$out" = 'JOINED|PENDING' ] && ok "a rejected user can ask again" || bad "second join_community: $out"
out="$(api 7 "select public.cancel_join()" commit)"
[ -z "$out" ] && ok "cancel_join removes the request" || bad "cancel_join: $out"

# 3. Two sessions ---------------------------------------------------------------------------------------------------
# race <user A> <sql A> <user B> <sql B>: A runs first and holds its transaction 3 s; B starts 1 s later.
race() {
  api "$1" "$2" commit 3 > "$T/a.out" &
  apid=$!
  sleep 1
  start="$(now_ms)"
  api "$3" "$4" commit > "$T/b.out"
  elapsed=$(( $(now_ms) - start ))
  wait "$apid"
  A="$(cat "$T/a.out")"
  B="$(cat "$T/b.out")"
}
waited() { [ "$elapsed" -ge 1500 ] && ok "  the second session waited for the first (${elapsed} ms)" || bad "  the second session did not wait (${elapsed} ms)"; }
state() { q "select coalesce((select status || '/' || coalesce(decided_by::text, '-') from public.community_members where community_id = '$C1' and user_id = '$(u "$1")'), 'no row')"; }
decide() { echo "select membership_status, decided_by from public.decide_member('$(u "$1")', '$2')"; }

race 1 "$(decide 8 APPROVED)" 2 "$(decide 8 REJECTED)"
[ "$A" = "APPROVED|$(u 1)" ] && ok "two administrators, opposite decisions: the first one is applied" || bad "first decision: $A"
case "$B" in *community-not-pending*) ok "  the second is refused with community-not-pending" ;; *) bad "second decision: $B" ;; esac
[ "$(state 8)" = "APPROVED/$(u 1)" ] && ok "  and changes nothing" || bad "state of user 8: $(state 8)"
waited

race 1 "$(decide 9 APPROVED)" 2 "$(decide 9 APPROVED)"
[ "$A" = "APPROVED|$(u 1)" ] && [ "$B" = "APPROVED|$(u 1)" ] && ok "two administrators, same decision: both see the first one's" || bad "same decision: $A / $B"
waited

join="select result, membership_status from public.join_community"
race 10 "$join('HARNESS56A')" 10 "$join('HARNESS56A')"
[ "$A" = 'JOINED|PENDING' ] && [ "$B" = 'JOINED|PENDING' ] && ok "two joins at once by one user both answer JOINED" || bad "double join: $A / $B"
[ "$(q "select count(*) from public.community_members where user_id = '$(u 10)'")" = 1 ] && ok "  and leave one request" || bad "  user 10 has more than one row"
waited

race 11 "$join('HARNESS56A')" 11 "$join('HARNESS56B')"
[ "$A" = 'JOINED|PENDING' ] && [ "$B" = 'ALREADY_MEMBER|PENDING' ] && ok "joins of two communities at once: one request, the other answers ALREADY_MEMBER" || bad "two communities: $A / $B"
[ "$(q "select count(*) from public.community_members where user_id = '$(u 11)'")" = 1 ] && ok "  and leave one request" || bad "  user 11 has more than one row"
waited

# AC-10.10: after four wrong codes, two more at the same moment: one is the fifth failure, the other is blocked.
for _ in 1 2 3 4; do api 6 "$join('WRONG56')" commit >/dev/null; done
race 6 "$join('WRONG56')" 6 "$join('HARNESS56A')"
[ "$A" = 'CODE_NOT_FOUND|' ] && ok "the fifth wrong code is counted" || bad "fifth wrong code: $A"
case "$B" in *rate-limited*) ok "  a sixth try at the same moment, even with a right code, is rate-limited" ;; *) bad "sixth try: $B" ;; esac
[ "$(q "select sum(hits) from porta_private.rate_limit_buckets where scope = 'join_code' and subject = '$(u 6)'")" = 5 ] && ok "  and five failures are on record" || bad "  the count of user 6 is not 5"
waited

race 1 "$(decide 12 APPROVED)" 12 "select public.cancel_join()"
case "$B" in *community-not-pending*) ok "approve then cancel: the cancel is refused" ;; *) bad "cancel after approve: $B" ;; esac
[ "$(state 12)" = "APPROVED/$(u 1)" ] && ok "  and the member stays approved" || bad "state of user 12: $(state 12)"
waited

race 13 "select public.cancel_join()" 1 "$(decide 13 APPROVED)"
[ -z "$A" ] && ok "cancel then approve: the cancel is applied" || bad "cancel: $A"
case "$B" in *community-not-pending*) ok "  and the decision is refused" ;; *) bad "decision after cancel: $B" ;; esac
[ "$(state 13)" = 'no row' ] && ok "  and no row is left" || bad "state of user 13: $(state 13)"
waited

echo
if [ "$failures" = 0 ]; then echo "All community membership checks passed."; else echo "$failures community membership check(s) failed."; exit 1; fi
