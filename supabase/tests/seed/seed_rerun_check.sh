#!/usr/bin/env bash
# Seed re-run check (INF #168, RQA-B-10; supabase/README.md "Seed"): running supabase/seed.sql again on a database whose demo
# data was changed by hand resets the demo memberships to the seeded state, removes anything a local session gave the
# newcomer, touches no other account, and creates no duplicate. `supabase test db` mounts only supabase/tests and cannot
# run the seed file, so this is a script with psql.
#
# LOCAL STACK ONLY (it changes demo rows and runs the seed twice): refuses any host but 127.0.0.1 or localhost.
#   usage: supabase/tests/seed/seed_rerun_check.sh        (from the repository root, after `supabase db reset`)
#   env:   DB_URL (default postgresql://postgres:postgres@127.0.0.1:54322/postgres)
# exit: 0 every assertion holds, 1 an assertion failed, 2 cannot run.
set -uo pipefail
DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
case "$DB_URL" in *@127.0.0.1:*|*@localhost:*) ;; *) echo "refused: local stack only" >&2; exit 2 ;; esac
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEED="$HERE/../../seed.sql"
[ -r "$SEED" ] || { echo "cannot read $SEED" >&2; exit 2; }
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }
q() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c "$1" | tr -d '\r'; }
seed() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -f "$SEED" >/dev/null; }

COMM=5eed0001-0000-4000-8000-000000000001
NEW=5eed0003-0000-4000-8000-000000000004
PEND=5eed0003-0000-4000-8000-000000000003
RES=5eed0003-0000-4000-8000-000000000001
[ "$(q "select count(*) from public.profiles where id = '$NEW'")" = 1 ] || { echo "cannot run: the demo accounts are missing (supabase db reset)" >&2; exit 2; }

seed
snap() { q "select (select count(*) from public.communities where id = '$COMM') || '/' || (select count(*) from public.gates where community_id = '$COMM') || '/' || (select count(*) from public.community_members where community_id = '$COMM') || '/' || (select count(*) from auth.users where email like '%@demo.porta.test')"; }
before="$(snap)"
seed
[ "$(snap)" = "$before" ] && ok "a second run changes no row count ($before: community/gates/memberships/accounts)" || bad "counts changed: $before -> $(snap)"
[ "$before" = "1/3/3/4" ] && ok "the seeded state is 1 community, 3 gates, 3 memberships, 4 accounts" || bad "unexpected seeded state $before"

# Local changes: approve the pending account, give the newcomer a membership and an active community, add a stranger.
q "update public.community_members set status = 'APPROVED', decided_at = now(), decided_by = '5eed0003-0000-4000-8000-000000000002' where user_id = '$PEND'" >/dev/null
q "insert into public.community_members (community_id, user_id, role, status, decided_at) values ('$COMM', '$NEW', 'RESIDENT', 'APPROVED', now())" >/dev/null
q "update public.profiles set active_community_id = '$COMM' where id = '$NEW'" >/dev/null
seed
[ "$(q "select status from public.community_members where user_id = '$PEND'")" = PENDING ] && ok "the pending demo account is PENDING again" || bad "the pending account was not reset"
[ "$(q "select decided_at is null from public.community_members where user_id = '$PEND'")" = t ] && ok "and carries no decided_at" || bad "decided_at was kept on a PENDING row"
[ "$(q "select count(*) from public.community_members where user_id = '$NEW'")" = 0 ] && ok "the newcomer has no membership again" || bad "the newcomer kept a membership"
[ "$(q "select active_community_id is null from public.profiles where id = '$NEW'")" = t ] && ok "and no active community" || bad "the newcomer kept an active community"
[ "$(q "select status from public.community_members where user_id = '$RES'")" = APPROVED ] && ok "the approved resident stays APPROVED" || bad "the resident changed"
[ "$(snap)" = "$before" ] && ok "no duplicate after the changed-data run" || bad "counts changed after the changed-data run"
[ "$(q "select ai_enabled from porta_private.ai_settings")" = t ] && ok "the local AI kill switch is on after a run" || bad "the AI kill switch is not on"

echo
if [ "$failures" = 0 ]; then echo "All seed re-run checks passed."; else echo "$failures seed re-run check(s) failed."; exit 1; fi
