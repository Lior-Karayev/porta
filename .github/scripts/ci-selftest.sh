#!/usr/bin/env bash
# Self-test of the CI helper scripts (#116): ci-reuse-result.sh (PR39-D2) and ci-check-merge-ref.sh (PR39-D3). It needs
# only bash and git; the GitHub CLI is replaced by a stub. Run by the "Format, analyze, test" job of Flutter CI.
# Exit 0 = every case behaved as expected.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REUSE="$HERE/ci-reuse-result.sh"
MERGEREF="$HERE/ci-check-merge-ref.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
failures=0
pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }

# ---------------------------------------------------------------- reuse (PR39-D2)
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ "${FAKE_RC:-0}" = 0 ] || exit "$FAKE_RC"
printf '%b' "${FAKE_RUNS:-}"
STUB
chmod +x "$T/bin/gh"

reuse() { # <expected true|false> <name> ; env of the case is set by the caller
  local want="$1" name="$2"
  : > "$T/out"
  PATH="$T/bin:$PATH" GITHUB_OUTPUT="$T/out" REPO=o/r HEAD_SHA=abc JOB_NAME="Format, analyze, test" bash "$REUSE" > "$T/log" 2>&1
  local rc=$? got
  got="$(sed -n 's/^reuse=//p' "$T/out" | tail -n 1)"
  [ "$rc" = 0 ] && [ "$got" = "$want" ] && pass "reuse $want: $name" || fail "reuse $want: $name (exit $rc, got '$got')"
}
RUN_OK='2026-12-21T10:00:00Z\tFormat, analyze, test\tcompleted\tsuccess\t11\n'
RUN_BAD='2026-12-21T10:05:00Z\tFormat, analyze, test\tcompleted\tfailure\t12\n'
RUN_OLD_BAD='2026-12-21T09:00:00Z	Format, analyze, test	completed	failure	10
'
RUN_OTHER='2026-12-21T10:09:00Z\tAndroid debug build\tcompleted\tfailure\t13\n'

export EVENT_NAME=pull_request EVENT_ACTION=edited BASE_CHANGED=false
FAKE_RUNS="$RUN_OK" reuse true  'a title or body edit after a success'
FAKE_RUNS="$RUN_OK$RUN_OTHER" reuse true  'a failure of another job does not matter'
FAKE_RUNS="$RUN_OLD_BAD$RUN_OK" reuse true  'an old failure followed by a success'
FAKE_RUNS="$RUN_OK$RUN_BAD" reuse false 'a success followed by a failure: the failure is not hidden'
FAKE_RUNS="$RUN_BAD" reuse false 'an earlier failure runs again'
FAKE_RUNS='2026-12-21T10:00:00Z\tFormat, analyze, test\tcompleted\tcancelled\t14\n' reuse false 'an earlier cancelled run runs again'
FAKE_RUNS='2026-12-21T10:00:00Z\tFormat, analyze, test\tcompleted\tskipped\t15\n' reuse false 'an earlier skipped run runs again'
FAKE_RUNS='\tFormat, analyze, test\tin_progress\t\t16\n' reuse false 'a run still in progress does not count'
FAKE_RUNS="$RUN_OTHER" reuse false 'no earlier run of this job'
FAKE_RUNS='' reuse false 'no check runs at all'
FAKE_RUNS="$RUN_OK" FAKE_RC=1 reuse false 'a lookup error runs the job'
BASE_CHANGED=true FAKE_RUNS="$RUN_OK" reuse false 'a base change (retarget) always runs everything'
EVENT_ACTION=synchronize FAKE_RUNS="$RUN_OK" reuse false 'a new push runs everything'
EVENT_ACTION=opened FAKE_RUNS="$RUN_OK" reuse false 'an opened PR runs everything'
EVENT_NAME=push EVENT_ACTION= FAKE_RUNS="$RUN_OK" reuse false 'a push event runs everything'
unset EVENT_NAME EVENT_ACTION BASE_CHANGED

# ---------------------------------------------------------------- merge ref (PR39-D3)
R="$T/repo"
mkdir -p "$R" && cd "$R" || exit 1
git init -q --bare -b main origin.git
git clone -q origin.git work 2>/dev/null
cd work || exit 1
git config user.email t@example.invalid; git config user.name t
git checkout -q -b main 2>/dev/null || git checkout -q main
echo a > a; git add a; git commit -q -m a; A="$(git rev-parse HEAD)"
git push -q origin main
git checkout -q -b feat; echo b > b; git add b; git commit -q -m b; B="$(git rev-parse HEAD)"
git checkout -q main
git merge -q --no-ff feat -m "merge ref"; M="$(git rev-parse HEAD)"          # the merge commit of the PR
git push -q origin "$M:refs/pull/1/merge"
git reset -q --hard "$A"
echo a2 > a2; git add a2; git commit -q -m a2; A2="$(git rev-parse HEAD)"     # the base moves on
git checkout -q --detach "$M"

mref() { # <expected 0|1> <name> ; HEAD_SHA/BASE_SHA/EVENT_NAME from the caller; runs in the current checkout
  local want="$1" name="$2"
  EVENT_NAME="${EVENT_NAME:-pull_request}" BASE_REF=main bash "$MERGEREF" > "$T/log" 2>&1
  local rc=$?
  [ "$rc" = "$want" ] && pass "merge ref exit $want: $name" || { fail "merge ref exit $want: $name (exit $rc)"; cat "$T/log"; }
}
git push -q origin "$A:refs/heads/main" -f
HEAD_SHA="$B" BASE_SHA="$A" mref 0 'fresh: the parents are the PR head and the base tip'
git push -q origin "$A2:refs/heads/main" -f
HEAD_SHA="$B" BASE_SHA="$A2" mref 1 'stale after a retarget: the merge has neither the event base nor the tip as first parent'
HEAD_SHA="$B" BASE_SHA="$A" mref 0 'the event is older than the merge but the merge matches the event base'
HEAD_SHA="$A2" BASE_SHA="$A" mref 1 'the PR head is not the second parent'
EVENT_NAME=push HEAD_SHA="$B" BASE_SHA="$A2" mref 0 'a push event does not use the merge ref'
# Shallow clone, as actions/checkout does with fetch-depth 1.
git push -q origin "$A:refs/heads/main" -f
cd "$R" || exit 1
rm -rf shallow && git init -q shallow && cd shallow || exit 1
git remote add origin "file://$R/origin.git"
git fetch -q --depth 1 origin refs/pull/1/merge && git checkout -q --detach FETCH_HEAD
HEAD_SHA="$B" BASE_SHA="$A" mref 0 'shallow clone (fetch-depth 1): the raw parents are read'
HEAD_SHA="$A2" BASE_SHA="$A" mref 1 'shallow clone: a wrong PR head is stale'
# A checkout that is the PR head itself (no merge commit needed).
cd "$R/work" || exit 1
git checkout -q --detach "$B"
HEAD_SHA="$B" BASE_SHA="$A" mref 0 'HEAD is the PR head (no merge commit)'
HEAD_SHA="$A" BASE_SHA="$A" mref 1 'HEAD is neither a merge nor the PR head'

echo
if [ "$failures" = 0 ]; then echo "All CI helper cases passed."; else echo "$failures case(s) failed."; exit 1; fi
