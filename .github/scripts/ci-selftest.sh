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

# ---------------------------------------------------------------- release guard (release/v*, Lior 21 Dec 2026)
GUARD="$HERE/release-guard.sh"
cd "$T" || exit 1
git init -q --bare -b main rg-origin.git
git clone -q rg-origin.git rg-work 2>/dev/null
cd rg-work || exit 1
git config user.email t@example.invalid; git config user.name t
git checkout -q -b main 2>/dev/null || git checkout -q main
mkdir -p supabase/migrations
echo a > supabase/migrations/20260101000000_a.sql; git add .; git commit -q -m "main 1"; git push -q origin main
git checkout -q -b develop
echo b > supabase/migrations/20260102000000_b.sql; git add .; git commit -q -m "dev b"; C1="$(git rev-parse HEAD)"
echo x > feature.txt; git add .; git commit -q -m "dev x"; C2="$(git rev-parse HEAD)"
echo c > supabase/migrations/20260103000000_c.sql; git add .; git commit -q -m "dev c"; C3="$(git rev-parse HEAD)"
git push -q origin develop
git checkout -q -b side main; echo s > side.txt; git add .; git commit -q -m "side only"; CS="$(git rev-parse HEAD)"   # never on develop
MAIN="$(git rev-parse main)"

rel_branch() { # <name> <commit...> : a release branch from main with these commits cherry-picked -x
  local name="$1"; shift
  git checkout -q -B "$name" "$MAIN"
  for c in "$@"; do git cherry-pick -x "$c" >/dev/null 2>&1 || { echo "cherry-pick failed for $c" >&2; return 1; }; done
  git rev-parse HEAD
}
guard() { # <expected 0|1> <name> ; HEAD_REF, HEAD_REPO, HEAD_SHA, PR_BODY from the caller
  local want="$1" name="$2"
  git checkout -q --detach "${HEAD_SHA}"
  HEAD_REPO="${HEAD_REPO:-o/r}" THIS_REPO=o/r BASE_SHA="$MAIN" GITHUB_STEP_SUMMARY="$T/summary" bash "$GUARD" > "$T/log" 2>&1
  local rc=$?
  [ "$rc" = "$want" ] && pass "release guard exit $want: $name" || { fail "release guard exit $want: $name (exit $rc)"; cat "$T/log"; }
}
review_body() { printf 'Release.\nIndependent review: https://example.test/reports/rel.md %s\n' "$1"; }

# Plain heads keep their rules
HEAD_SHA="$C3" HEAD_REF=develop PR_BODY='' guard 0 'develop head: no extra rule'
HEAD_SHA="$C3" HEAD_REF=hotfix/9-fix PR_BODY='' guard 0 'hotfix/* head: no extra rule'
HEAD_SHA="$C3" HEAD_REF=feature/x PR_BODY='' guard 1 'any other head is refused'
HEAD_SHA="$C3" HEAD_REF=develop HEAD_REPO=fork/r PR_BODY='' guard 1 'a fork branch is refused'

# A good selective release: cherry-picked, on main, migrations a,b are a prefix of develop's a,b,c, review for this head
R1="$(rel_branch release/v1.0.0 "$C1" "$C2")"
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY="$(review_body "$R1")" guard 0 'release/v*: traceable, prefix, reviewed head'

# Review rule
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY='no review mentioned' guard 1 'release/v*: no review line'
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY="$(review_body "$C3")" guard 1 'release/v*: the review is for another head'
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY="Independent review: pending $R1" guard 1 'release/v*: the review line has no link'
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY="Independent review: https://example.test/r.md ${R1:0:12}" guard 1 'release/v*: an abbreviated head SHA is not enough'
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY="See https://example.test/r.md for $R1" guard 1 'release/v*: the line must be an "Independent review" line'

# Ancestry: main moved on, the branch is no longer on it
git checkout -q main; echo m > main2.txt; git add .; git commit -q -m "main 2"; git push -q origin main
MAIN="$(git rev-parse main)"
git fetch -q origin
HEAD_SHA="$R1" HEAD_REF=release/v1.0.0 PR_BODY="$(review_body "$R1")" guard 1 'release/v*: main moved on, the merge base is not the main head'
R1B="$(rel_branch release/v1.0.1 "$C1" "$C2")"
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="$(review_body "$R1B")" guard 0 'release/v*: re-cut on the current main passes'

# Traceability
git checkout -q -B release/v1.1.0 "$MAIN"; git cherry-pick -x "$C1" >/dev/null 2>&1; echo own > own.txt; git add .; git commit -q -m "release only fix"
R2="$(git rev-parse HEAD)"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$(review_body "$R2")" guard 1 'release/v*: a commit without a cherry-pick trailer'
BP="$(printf 'Release.\nIndependent review: https://example.test/r.md %s\n\n## Backports\n- %s hand-written fix\n\n## Other\n' "$R2" "$R2")"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 0 'release/v*: the commit is listed by full SHA in Backports'
BP="$(printf 'Release.\nIndependent review: https://example.test/r.md %s\n\n## Backports\n- %s hand-written fix\n' "$R2" "${R2:0:9}")"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 0 'release/v*: the commit is listed by a 9-character SHA in Backports'
BP="$(printf 'Release.\nIndependent review: https://example.test/r.md %s\n\n## Notes\n- %s hand-written fix\n' "$R2" "$R2")"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 1 'release/v*: a SHA outside the Backports section does not count'
git checkout -q -B release/v1.2.0 "$MAIN"; git cherry-pick -x "$CS" >/dev/null 2>&1
R3="$(git rev-parse HEAD)"
HEAD_SHA="$R3" HEAD_REF=release/v1.2.0 PR_BODY="$(review_body "$R3")" guard 1 'release/v*: the cherry-pick source is not on develop'

# Migration order: c without b is a gap, not a prefix
R4="$(rel_branch release/v1.3.0 "$C3")"
HEAD_SHA="$R4" HEAD_REF=release/v1.3.0 PR_BODY="$(review_body "$R4")" guard 1 'release/v*: migrations a and c are not a prefix of a, b, c'
R5="$(rel_branch release/v1.4.0 "$C1" "$C3")"
HEAD_SHA="$R5" HEAD_REF=release/v1.4.0 PR_BODY="$(review_body "$R5")" guard 0 'release/v*: migrations a, b, c are the whole list (prefix)'

# An empty release
git checkout -q -B release/v1.5.0 "$MAIN"; R6="$(git rev-parse HEAD)"
HEAD_SHA="$R6" HEAD_REF=release/v1.5.0 PR_BODY="$(review_body "$R6")" guard 1 'release/v*: no commit beyond main'

# PR200-01: the migration rule compares (blob id, name): deleting or editing a migration of main is refused, even when the
# commit is listed in Backports
git checkout -q -B release/v2.0.0 "$MAIN"; git rm -q supabase/migrations/20260101000000_a.sql; git commit -q -m "drop a"
R7="$(git rev-parse HEAD)"
BP="$(printf 'Release.\nIndependent review: https://example.test/r.md %s\n\n## Backports\n- %s drop a\n' "$R7" "$R7")"
HEAD_SHA="$R7" HEAD_REF=release/v2.0.0 PR_BODY="$BP" guard 1 'release/v*: deleting a migration of main is refused (even listed in Backports)'
grep -q "Migration of main changed" "$T/log" && pass "release guard: the deletion is named as a changed migration of main" || fail "release guard: no message for the deleted migration"
git checkout -q -B release/v2.0.1 "$MAIN"; echo changed > supabase/migrations/20260101000000_a.sql; git commit -q -am "edit a"
R8="$(git rev-parse HEAD)"
BP="$(printf 'Release.\nIndependent review: https://example.test/r.md %s\n\n## Backports\n- %s edit a\n' "$R8" "$R8")"
HEAD_SHA="$R8" HEAD_REF=release/v2.0.1 PR_BODY="$BP" guard 1 'release/v*: editing the content of a migration of main is refused'
git checkout -q -B release/v2.0.2 "$MAIN"; git cherry-pick -x "$C1" >/dev/null 2>&1; echo changed > supabase/migrations/20260102000000_b.sql; git commit -q -am "edit b"
R9="$(git rev-parse HEAD)"
BP="$(printf 'Release.\nIndependent review: https://example.test/r.md %s\n\n## Backports\n- %s edit b\n' "$R9" "$R9")"
HEAD_SHA="$R9" HEAD_REF=release/v2.0.2 PR_BODY="$BP" guard 1 'release/v*: a migration that differs from develop'"'"'s content is refused'

# PR200-02: only the visible body counts (no HTML comment, no code block), and every exemption is named
REV="Independent review: https://example.test/r.md $R2"
BP="$(printf 'Release.\n%s\n\n<!--\n## Backports\n- %s fix\n-->\n' "$REV" "$R2")"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 1 'release/v*: a Backports section inside an HTML comment does not count'
BP="$(printf 'Release.\n%s\n\n```\n## Backports\n- %s fix\n```\n' "$REV" "$R2")"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 1 'release/v*: a Backports section inside a code block does not count'
BP="$(printf 'Release.\n%s\n\n<!-- hidden\n## Backports\n- %s fix\n' "$REV" "$R2")"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 1 'release/v*: an unclosed HTML comment hides the rest of the body'
BP="$(printf 'Release.\n%s\n\n## Backports\n- %s hand-written fix\n' "$REV" "$R2")"
: > "$T/summary"
HEAD_SHA="$R2" HEAD_REF=release/v1.1.0 PR_BODY="$BP" guard 0 'release/v*: a visible Backports section passes'
grep -q "Backport exemptions" "$T/log" && pass "release guard: the exemption is a ::warning" || fail "release guard: no ::warning for the exemption"
grep -q "$R2" "$T/summary" && grep -q "release only fix" "$T/summary" && pass "release guard: the job summary names the exempted commit (SHA and subject)" || fail "release guard: the summary does not name the exempted commit"

# PR200-03: the review line is read from the visible body, and the SHA is bounded
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="$(printf 'Release.\n<!-- Independent review: https://example.test/r.md %s -->\n' "$R1B")" guard 1 'release/v*: a review line inside an HTML comment does not count'
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="Independent review: https://example.test/r.md ${R1B}a" guard 1 'release/v*: the head SHA followed by another hex digit does not count'
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="Independent review: https://example.test/r.md ${R1B}." guard 0 'release/v*: the head SHA followed by a full stop counts'

# PR200-06: the body is read at run time when PR_NUMBER is set; an old event body is not used
mkdir -p "$T/ghbin"
cat > "$T/ghbin/gh" <<'STUB'
#!/usr/bin/env bash
[ "${FAKE_RC:-0}" = 0 ] || exit "$FAKE_RC"
case "$2" in repos/*/pulls/*) printf '%s' "$FAKE_BODY" ;; *) exit 1 ;; esac
STUB
chmod +x "$T/ghbin/gh"
live() { # <expected> <name> ; PR_BODY (event body), FAKE_BODY (live body), FAKE_RC from the caller
  local want="$1" name="$2"
  git checkout -q --detach "${HEAD_SHA}"
  PATH="$T/ghbin:$PATH" PR_NUMBER=5 HEAD_REPO=o/r THIS_REPO=o/r BASE_SHA="$MAIN" GITHUB_STEP_SUMMARY="$T/summary" bash "$GUARD" > "$T/log" 2>&1
  local rc=$?
  [ "$rc" = "$want" ] && pass "release guard (live body) exit $want: $name" || { fail "release guard (live body) exit $want: $name (exit $rc)"; cat "$T/log"; }
}
GOOD="$(review_body "$R1B")"
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY='' FAKE_BODY="$GOOD" live 0 'the live body has the review, the event body is empty'
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="$GOOD" FAKE_BODY='review removed since' live 1 'the event body is old, the live body has no review line'
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="$GOOD" FAKE_BODY="$GOOD" FAKE_RC=1 live 1 'the live body cannot be read: the release is refused'

# PR200-04 (advisory): a forged trailer is flagged by the patch-id comparison, not refused
git checkout -q -B release/v3.0.0 "$MAIN"; echo forged > forged.txt; git add .; git commit -q -m "forged" -m "(cherry picked from commit $C2)"
R10="$(git rev-parse HEAD)"
: > "$T/summary"
HEAD_SHA="$R10" HEAD_REF=release/v3.0.0 PR_BODY="$(review_body "$R10")" guard 0 'release/v*: a forged trailer passes the rule (a claim, not a content check)'
grep -q "DIFFERS" "$T/summary" && pass "release guard: the summary flags the cherry-pick whose content differs from its source" || fail "release guard: the content difference is not flagged"
: > "$T/summary"
HEAD_SHA="$R1B" HEAD_REF=release/v1.0.1 PR_BODY="$(review_body "$R1B")" guard 0 'release/v*: genuine cherry-picks again'
grep -q "same patch" "$T/summary" && ! grep -q "DIFFERS" "$T/summary" && pass "release guard: genuine cherry-picks are marked as the same patch" || fail "release guard: genuine cherry-picks are not marked as the same patch"

# Bootstrap: no develop yet
git push -q origin --delete develop 2>/dev/null
git fetch -q --prune origin
HEAD_SHA="$R1B" HEAD_REF=feature/anything PR_BODY='' guard 0 'bootstrap: before develop exists the rule does not apply'

# ---------------------------------------------------------------- Deno check script (no function, missing deno.json, failing test)
DENOCHK="$HERE/ci-deno-functions.sh"
mkdir -p "$T/denobin"
cat > "$T/denobin/deno" <<'STUB'
#!/usr/bin/env bash
# stub: records the sub-command; "test" fails when the folder holds FAIL_TEST
echo "$1" >> "$DENO_LOG"
[ "$1" = "--version" ] && { echo "deno stub"; exit 0; }
[ "$1" = test ] && [ -f FAIL_TEST ] && exit 1
[ "$1" = fmt ] && [ -f FAIL_FMT ] && exit 1
[ "$1" = lint ] && [ -f FAIL_LINT ] && exit 1
exit 0
STUB
chmod +x "$T/denobin/deno"
deno_case() { # <expected 0|1> <name> <root> ; DENO_LOG is reset
  local want="$1" name="$2" root="$3"
  : > "$T/deno.log"
  PATH="$T/denobin:$PATH" DENO_LOG="$T/deno.log" bash "$DENOCHK" "$root" > "$T/log" 2>&1
  local rc=$?
  [ "$rc" = "$want" ] && pass "deno check exit $want: $name" || { fail "deno check exit $want: $name (exit $rc)"; cat "$T/log"; }
}
F="$T/functions"
rm -rf "$F"; deno_case 0 'no supabase/functions folder at all passes with a notice' "$F"
grep -q "No Edge Function" "$T/log" && pass "deno check: the no-function pass prints its notice" || fail "deno check: no notice for the no-function pass"
mkdir -p "$F/_shared"; echo x > "$F/_shared/util.ts"
deno_case 0 'only a shared folder (no index.ts, no deno.json) passes' "$F"
mkdir -p "$F/ai-draft"; echo x > "$F/ai-draft/index.ts"
deno_case 1 'an index.ts without a deno.json fails' "$F"
echo '{}' > "$F/ai-draft/deno.json"
deno_case 0 'a function with deno.json and passing checks passes' "$F"
grep -q '^test$' "$T/deno.log" && grep -q '^fmt$' "$T/deno.log" && grep -q '^lint$' "$T/deno.log" \
  && pass "deno check: fmt, lint and test all ran" || fail "deno check: fmt, lint and test did not all run"
touch "$F/ai-draft/FAIL_TEST"
deno_case 1 'a failing test fails the check (not masked by the missing-function rule)' "$F"
rm -f "$F/ai-draft/FAIL_TEST"; mkdir -p "$F/push-send"; echo x > "$F/push-send/index.ts"
deno_case 1 'one function without deno.json among tested ones fails' "$F"
rm -rf "$F/push-send"
touch "$F/ai-draft/FAIL_FMT"; deno_case 1 'a failing deno fmt fails the check' "$F"; rm -f "$F/ai-draft/FAIL_FMT"
touch "$F/ai-draft/FAIL_LINT"; deno_case 1 'a failing deno lint fails the check' "$F"; rm -f "$F/ai-draft/FAIL_LINT"
deno_case 0 'and the same function passes again once fmt, lint and test pass' "$F"
# functions exist but there is no deno on the PATH: not masked as a pass
mkdir -p "$T/nodeno"; cp "$(command -v head)" "$T/nodeno/head"
BASH_BIN="$(command -v bash)"
PATH="$T/nodeno" DENO_LOG="$T/deno.log" "$BASH_BIN" "$DENOCHK" "$F" > "$T/log" 2>&1; rc=$?
[ "$rc" = 1 ] && pass "deno check exit 1: functions exist but deno is missing" || { fail "deno check exit 1: functions exist but deno is missing (exit $rc)"; cat "$T/log"; }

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

# ---------------------------------------------------------------- review gates of develop (D-87)
if "$PYBIN" -I -m unittest discover -s "$HERE" -p 'test_review_gates.py' > "$T/gates.log" 2>&1; then
  pass "review-gates: unit tests ($(sed -n 's/^Ran \([0-9]*\) tests.*/\1/p' "$T/gates.log") tests)"
else
  fail "review-gates: unit tests"; tail -n 30 "$T/gates.log"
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
