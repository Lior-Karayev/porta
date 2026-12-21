#!/usr/bin/env bash
# Self-test of the CI helper scripts (#116): ci-reuse-result.sh (PR39-D2, PR182-01) and ci-check-merge-ref.sh (PR39-D3). It needs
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

# ---------------------------------------------------------------- reuse (PR39-D2, PR182-01)
mkdir -p "$T/bin" "$T/runs"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
# gh api <path> ...: the check runs of the commit come from FAKE_RUNS; a workflow run comes from $STUB_RUNS/<id>.
[ "${FAKE_RC:-0}" = 0 ] || exit "$FAKE_RC"
case "$2" in
  repos/*/commits/*/check-runs*) printf '%s' "${FAKE_RUNS:-}" | sed 's/@T@/\t/g; s/@N@/\n/g' ;;
  repos/*/actions/runs/*) f="$STUB_RUNS/${2##*/}"; [ -f "$f" ] && cat "$f" || exit 1 ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$T/bin/gh"

# The current event: pull request 7, base main at BASE1, run 900, workflow "Flutter CI".
export EVENT_NAME=pull_request EVENT_ACTION=edited BASE_CHANGED=false PR_NUMBER=7 BASE_REF=main BASE_SHA=base1 RUN_ID=900 WORKFLOW_NAME='Flutter CI'
export STUB_RUNS="$T/runs"
setrun() { printf '%s\t%s\t%s\n' "$2" "$3" "$4" > "$T/runs/$1"; } # <run id> <event> <workflow name> <pr list>
runs_clear() { rm -f "$T"/runs/*; }
reuse() { # <expected true|false> <name> ; env of the case is set by the caller
  local want="$1" name="$2"
  : > "$T/out"
  PATH="$T/bin:$PATH" GITHUB_OUTPUT="$T/out" REPO=o/r HEAD_SHA=abc JOB_NAME="Format, analyze, test" bash "$REUSE" > "$T/log" 2>&1
  local rc=$? got
  got="$(sed -n 's/^reuse=//p' "$T/out" | tail -n 1)"
  [ "$rc" = 0 ] && [ "$got" = "$want" ] && pass "reuse $want: $name" || fail "reuse $want: $name (exit $rc, got '$got')"
}
# One check run (fields joined with @T@, rows with @N@; the gh stub turns them into tabs and newlines): <id> <name> <status> <conclusion> <workflow run>
cr() { printf '%s@T@%s@T@%s@T@%s@T@https://github.com/o/r/actions/runs/%s/job/%s@N@' "$1" "$2" "$3" "$4" "$5" "$(( $1 + 5000 ))"; }
J='Format, analyze, test'
GOOD_PR='7:main:base1'
runs_clear
setrun 11 pull_request 'Flutter CI' "$GOOD_PR"
setrun 12 pull_request 'Flutter CI' "$GOOD_PR"
setrun 13 pull_request 'Flutter CI' "$GOOD_PR"
setrun 21 push 'Flutter CI' ''
setrun 22 pull_request 'Flutter CI' '8:main:base1'
setrun 23 pull_request 'Flutter CI' '7:develop:base1'
setrun 24 pull_request 'Flutter CI' '7:main:base0'
setrun 25 pull_request 'Other workflow' "$GOOD_PR"
setrun 26 pull_request 'Flutter CI' "8:main:base1,7:main:base1"
setrun 27 pull_request 'Flutter CI' ''

FAKE_RUNS="$(cr 101 "$J" completed success 11)" reuse true  'a title or body edit after a success of this PR on the same base'
FAKE_RUNS="$(cr 101 "$J" completed success 11)$(cr 102 'Android debug build' completed failure 11)" reuse true  'a failure of another job does not matter'
FAKE_RUNS="$(cr 100 "$J" completed failure 12)$(cr 101 "$J" completed success 11)" reuse true  'an old failure followed by a newer success'
FAKE_RUNS="$(cr 101 "$J" completed success 11)$(cr 100 "$J" completed failure 12)" reuse true  'the newest is decided by the check-run id, not by the order of the list'
FAKE_RUNS="$(cr 101 "$J" completed success 11)$(cr 102 "$J" completed failure 12)" reuse false 'a success followed by a failure: the failure is not hidden'
FAKE_RUNS="$(cr 101 "$J" completed failure 11)" reuse false 'an earlier failure runs again'
FAKE_RUNS="$(cr 101 "$J" completed cancelled 11)" reuse false 'an earlier cancelled run runs again'
FAKE_RUNS="$(cr 101 "$J" completed skipped 11)" reuse false 'an earlier skipped run runs again'
FAKE_RUNS="$(cr 101 "$J" completed success 11)$(cr 102 "$J" in_progress '' 12)" reuse false 'PR182-01: a success followed by a newer run in progress (a retarget run) blocks the reuse'
FAKE_RUNS="$(cr 101 "$J" completed success 11)$(cr 102 "$J" queued '' 12)" reuse false 'PR182-01: a success followed by a newer queued run blocks the reuse'
FAKE_RUNS="$(cr 100 "$J" in_progress '' 12)$(cr 101 "$J" completed success 11)" reuse false 'PR182-01: an older run still in progress also blocks the reuse'
FAKE_RUNS="$(cr 101 "$J" completed success 11)$(cr 102 "$J" in_progress '' 900)" reuse true  'the job of this very run (in progress) is not counted'
FAKE_RUNS="$(cr 101 "$J" in_progress '' 12)" reuse false 'a run still in progress does not count'
FAKE_RUNS="$(cr 101 "$J" completed success 21)" reuse false 'PR182-01: a success from a push run'
FAKE_RUNS="$(cr 101 "$J" completed success 22)" reuse false 'PR182-01: a success from another pull request'
FAKE_RUNS="$(cr 101 "$J" completed success 23)" reuse false 'PR182-01: a success from the same PR against another base branch'
FAKE_RUNS="$(cr 101 "$J" completed success 24)" reuse false 'PR182-01: a success from the same PR against an earlier base commit'
FAKE_RUNS="$(cr 101 "$J" completed success 25)" reuse false 'PR182-01: a success from another workflow'
FAKE_RUNS="$(cr 101 "$J" completed success 27)" reuse false 'a success of a run that names no pull request'
FAKE_RUNS="$(cr 101 "$J" completed success 26)" reuse true  'a run that names several pull requests, one of them this one'
FAKE_RUNS="$(cr 101 "$J" completed success 99)" reuse false 'the workflow run of the success cannot be read'
FAKE_RUNS="$(printf '101@T@%s@T@completed@T@success@T@@N@' "$J")" reuse false 'a success that does not say which run it belongs to'
FAKE_RUNS="$(cr 101 'Android debug build' completed success 11)" reuse false 'no earlier run of this job'
FAKE_RUNS='' reuse false 'no check runs at all'
FAKE_RUNS="$(cr 101 "$J" completed success 11)" FAKE_RC=1 reuse false 'a lookup error runs the job'
BASE_CHANGED=true FAKE_RUNS="$(cr 101 "$J" completed success 11)" reuse false 'a base change (retarget) always runs everything'
BASE_SHA=base2 FAKE_RUNS="$(cr 101 "$J" completed success 11)" reuse false 'PR182-01: the base moved since the earlier success'
EVENT_ACTION=synchronize FAKE_RUNS="$(cr 101 "$J" completed success 11)" reuse false 'a new push runs everything'
EVENT_ACTION=opened FAKE_RUNS="$(cr 101 "$J" completed success 11)" reuse false 'an opened PR runs everything'
EVENT_NAME=push EVENT_ACTION= FAKE_RUNS="$(cr 101 "$J" completed success 11)" reuse false 'a push event runs everything'
unset EVENT_NAME EVENT_ACTION BASE_CHANGED PR_NUMBER BASE_REF BASE_SHA RUN_ID WORKFLOW_NAME STUB_RUNS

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

# ---------------------------------------------------------------- detect-app keeps a full clone full (PR182-02)
DETECT="$HERE/detect-app.sh"
cd "$T" || exit 1
git init -q --bare -b main det-origin.git
git clone -q det-origin.git det-seed 2>/dev/null
( cd det-seed && git config user.email t@example.invalid && git config user.name t && git checkout -q -b main 2>/dev/null
  mkdir -p test && echo 'name: x' > pubspec.yaml && echo 'void main() {}' > test/a_test.dart
  git add . && git commit -q -m one && echo more > f && git add f && git commit -q -m two && git push -q origin main )
git clone -q "file://$T/det-origin.git" det-full 2>/dev/null
( cd det-full && GITHUB_OUTPUT="$T/det.out" bash "$DETECT" > "$T/det.log" 2>&1 ); rc=$?
[ "$rc" = 0 ] && [ "$(git -C det-full rev-parse --is-shallow-repository)" = false ]   && pass "detect-app: a complete clone is still complete afterwards" || fail "detect-app: a complete clone became shallow or failed (exit $rc)"
git clone -q --depth 1 "file://$T/det-origin.git" det-shallow 2>/dev/null
( cd det-shallow && GITHUB_OUTPUT="$T/det.out" bash "$DETECT" > "$T/det.log" 2>&1 ); rc=$?
[ "$rc" = 0 ] && grep -q '^app=true' "$T/det.out" && pass "detect-app: a shallow clone still detects the app" || fail "detect-app: a shallow clone failed (exit $rc)"

# ---------------------------------------------------------------- setup-run lint, generator and run files (INF #185)
cd "$HERE/../.." || exit 1
PYBIN=python3
"$PYBIN" -c 1 >/dev/null 2>&1 || PYBIN=python
if "$PYBIN" -I -m unittest discover -s "$HERE" -p 'test_setup_run.py' > "$T/unit.log" 2>&1; then
  pass "setup-run: unit tests of the allowlist lint and the SQL generator ($(sed -n 's/^Ran \([0-9]*\) tests.*/\1/p' "$T/unit.log") tests)"
else
  fail "setup-run: unit tests"; tail -n 30 "$T/unit.log"
fi
shopt -s nullglob
runfiles=0
for f in supabase/setup/runs/*.sql; do
  runfiles=$((runfiles + 1))
  if "$PYBIN" -I "$HERE/setup-run.py" lint "$f" > /dev/null 2> "$T/lint.err"; then pass "setup-run: $f passes the allowlist"; else fail "setup-run: $f is refused: $(head -c 300 "$T/lint.err")"; fi
done
[ "$runfiles" = 0 ] && pass "setup-run: no run file yet on this branch (nothing to lint)"
shopt -u nullglob

echo
if [ "$failures" = 0 ]; then echo "All CI helper cases passed."; else echo "$failures case(s) failed."; exit 1; fi
