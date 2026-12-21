#!/usr/bin/env bash
# Two-session proofs for the rate-limit helpers (INF #168; RQA-B-02, B-09; CONTRACTS.md 9.3). pgTAP runs in one
# session and cannot show what happens between sessions; this script opens real parallel psql sessions.
#
# It proves:
#   1. serialisation: 12 sessions each do require -> hit -> commit for one subject with a limit of 5: exactly 5 pass and
#      7 are refused with rate-limited, because each one sees the hits the earlier one committed;
#   2. the subject lock is transaction-level: a second session waits while the first transaction is open and goes on
#      the moment it commits, a third session sees the waiter in pg_locks, and one connection that ran a committed
#      transaction holds no advisory lock afterwards (a session-level pg_advisory_lock would stay);
#   3. the rollback rule: a hit in a transaction that rolls back is not counted, one that commits is;
#   4. the isolation precondition: check and require refuse REPEATABLE READ and SERIALIZABLE with rate-limit-invalid,
#      work under READ COMMITTED, and a read-only count is allowed under every level.
#
# LOCAL STACK ONLY (it writes and deletes rows of the scope conc_test): refuses any database host but 127.0.0.1 or
# localhost. Not part of `supabase test db`; CI does not run it (a workflow change is reserved, like ai_quota_concurrency.sh).
#
#   usage: supabase/tests/concurrency/rate_limit_concurrency.sh        (from the repository root)
#   env:   DB_URL (default postgresql://postgres:postgres@127.0.0.1:54322/postgres)
# exit:  0 every assertion holds, 1 an assertion failed, 2 cannot run.
set -uo pipefail

DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
case "$DB_URL" in
  *@127.0.0.1:*|*@localhost:*) ;;
  *) echo "refused: this script runs against the local stack only" >&2; exit 2 ;;
esac

T="$(mktemp -d)"
cleanup() { psql "$DB_URL" -Atq -c "delete from porta_private.rate_limit_buckets where scope = 'conc_test'" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; failures=$((failures + 1)); }
q() { psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c "$1" | tr -d '\r'; }
now_ms() { echo $(( $(date +%s%N) / 1000000 )); }

q "select 1 from pg_proc where proname = 'rate_limit_require'" | grep -q 1 \
  || { echo "cannot run: the rate_limit_* helpers are missing (supabase db reset)" >&2; exit 2; }
q "delete from porta_private.rate_limit_buckets where scope = 'conc_test'" >/dev/null
USED="select porta_private.rate_limit_used('conc_test', '%s', now(), 3600)"

# 1. Serialisation -------------------------------------------------------------------------------------------------
for i in $(seq 1 12); do
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 > "$T/s1-$i.out" 2>&1 <<'SQL' &
begin;
select porta_private.rate_limit_require('conc_test', 'burst-user', 5, now(), 3600);
select porta_private.rate_limit_hit('conc_test', 'burst-user', now(), 3600);
commit;
SQL
done
wait
passed="$(grep -L 'rate-limited' "$T"/s1-*.out | wc -l | tr -d ' ')"
refused="$(grep -l 'rate-limited' "$T"/s1-*.out | wc -l | tr -d ' ')"
used="$(q "$(printf "$USED" burst-user)")"
[ "$passed" = 5 ] && ok "12 parallel require+hit transactions: exactly 5 passed" || bad "passed $passed, expected 5"
[ "$refused" = 7 ] && ok "7 were refused with rate-limited" || bad "refused $refused, expected 7"
[ "$used" = 5 ] && ok "the counter is exactly 5 (the limit): no burst got past the guard" || bad "the counter is $used, expected 5"
grep -qi 'deadlock\|could not serialize' "$T"/s1-*.out && bad "a session reported a deadlock or a serialisation failure" || ok "no deadlock and no serialisation failure"

# 2. The lock is transaction-level: the second session waits, then goes on at the first commit ---------------------
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 > "$T/a.out" 2>&1 <<'SQL' &
begin;
select porta_private.rate_limit_require('conc_test', 'lock-user', 5, now(), 3600);
select pg_sleep(3);
commit;
SQL
sleep 1
start="$(now_ms)"
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 > "$T/b.out" 2>&1 <<'SQL' &
begin;
select porta_private.rate_limit_require('conc_test', 'lock-user', 5, now(), 3600);
commit;
SQL
bpid=$!
sleep 1
waiting="$(q "select count(*) from pg_locks where locktype = 'advisory' and not granted")"
granted="$(q "select count(*) from pg_locks where locktype = 'advisory' and granted and mode = 'ExclusiveLock'")"
wait "$bpid"
elapsed=$(( $(now_ms) - start ))
wait
[ "$waiting" -ge 1 ] && ok "while the first transaction is open the second one waits for the advisory lock (pg_locks: $waiting waiting)" || bad "no waiting advisory lock was seen"
[ "$granted" -ge 1 ] && ok "the first transaction holds the lock" || bad "no granted advisory lock was seen"
[ "$elapsed" -ge 1500 ] && ok "the second session went on only after the first committed (${elapsed} ms)" || bad "the second session did not wait (${elapsed} ms)"
! grep -q '[A-Za-z]' "$T/b.out" && ok "the second session then succeeded (no error)" || bad "the second session failed: $(head -c 200 "$T/b.out")"
held="$(psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 <<'SQL' | tail -1 | tr -d '\r'
begin;
select porta_private.rate_limit_require('conc_test', 'lock-user2', 5, now(), 3600);
commit;
select count(*) from pg_locks where pid = pg_backend_pid() and locktype = 'advisory';
SQL
)"
[ "$held" = 0 ] && ok "after the commit the same connection holds no advisory lock (transaction-level, safe on a pooled connection)" || bad "the connection still holds $held advisory lock(s)"

# 3. The rollback rule ---------------------------------------------------------------------------------------------
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
begin;
select porta_private.rate_limit_hit('conc_test', 'rb-user', now(), 3600);
rollback;
SQL
[ "$(q "$(printf "$USED" rb-user)")" = 0 ] && ok "a hit in a transaction that rolls back is not counted" || bad "a rolled-back hit was counted"
psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 >/dev/null <<'SQL'
begin;
select porta_private.rate_limit_hit('conc_test', 'rb-user', now(), 3600);
commit;
SQL
[ "$(q "$(printf "$USED" rb-user)")" = 1 ] && ok "a hit in a transaction that commits is counted" || bad "a committed hit was not counted"

# 4. The isolation precondition ------------------------------------------------------------------------------------
for level in 'repeatable read' 'serializable'; do
  for fn in "porta_private.rate_limit_require('conc_test', 'iso-user', 5, now(), 3600)" \
            "(select allowed from porta_private.rate_limit_check('conc_test', 'iso-user', 5, now(), 3600))"; do
    out="$(psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 2>&1 <<SQL
begin isolation level $level;
select $fn;
commit;
SQL
)"
    case "$out" in *rate-limit-invalid*) ok "$level: $(echo "$fn" | grep -o "rate_limit_[a-z]*" | head -1) is refused with rate-limit-invalid" ;; *) bad "$level: $(echo "$fn" | grep -o "rate_limit_[a-z]*" | head -1) was not refused ($out)" ;; esac
  done
  out="$(psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 2>&1 <<SQL
begin isolation level $level;
select porta_private.rate_limit_used('conc_test', 'iso-user', now(), 3600);
commit;
SQL
)"
  [ "$(echo "$out" | tr -d '\r')" = 0 ] && ok "$level: the read-only count is allowed" || bad "$level: rate_limit_used failed ($out)"
done
out="$(psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 2>&1 <<'SQL'
begin isolation level read committed;
select porta_private.rate_limit_require('conc_test', 'iso-user', 5, now(), 3600);
commit;
SQL
)"
[ -z "$out" ] && ok "read committed: require passes" || bad "read committed: require failed ($out)"

echo
if [ "$failures" = 0 ]; then echo "All rate-limit concurrency checks passed."; else echo "$failures rate-limit concurrency check(s) failed."; exit 1; fi
