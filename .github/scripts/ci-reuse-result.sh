#!/usr/bin/env bash
# PR39-D2 (#116): a PR title or body edit fires the `edited` event too, and it used to re-run every job and put the
# required checks back to pending. A job calls this script first. It writes reuse=true to GITHUB_OUTPUT only when
#   - the event is a pull_request `edited` event WITHOUT a base change (a retarget always re-runs everything), and
#   - the NEWEST-created run of the same job for this head commit (not counting this run) is completed with the
#     conclusion `success`, and no other run of the job for this commit is still queued or in progress, and
#   - that run belongs to a pull_request run of this workflow for THIS pull request, with the same base branch and the
#     same base commit as the current event (PR182-01): a success from a push run, from another pull request or from
#     an earlier base proves nothing about the tree this event would test.
# Then the job reports success again at once, without repeating the work. In every other case (a failed, cancelled,
# skipped, missing or still running earlier result, a lookup error, any other event) it writes reuse=false and the job
# runs for real, so a failure is never hidden by an edit.
#
# env: EVENT_NAME, EVENT_ACTION, BASE_CHANGED (true when the event carries changes.base), REPO, HEAD_SHA, JOB_NAME,
#      PR_NUMBER, BASE_REF, BASE_SHA (the pull request's base commit in this event), RUN_ID (this run, excluded),
#      WORKFLOW_NAME, GH_TOKEN (needs checks: read and actions: read), GITHUB_OUTPUT. The GitHub CLI `gh` must be on the PATH.
set -uo pipefail

out() { echo "reuse=$1" >> "${GITHUB_OUTPUT:-/dev/null}"; }
no() { echo "::notice title=No reuse::$1; the job runs in full."; out false; exit 0; }

if [ "${EVENT_NAME:-}" != pull_request ] || [ "${EVENT_ACTION:-}" != edited ] || [ "${BASE_CHANGED:-false}" = true ]; then
  out false
  exit 0
fi
: "${REPO:?}" "${HEAD_SHA:?}" "${JOB_NAME:?}" "${PR_NUMBER:?}" "${BASE_REF:?}" "${BASE_SHA:?}" "${RUN_ID:?}" "${WORKFLOW_NAME:?}"

if ! runs="$(gh api "repos/${REPO}/commits/${HEAD_SHA}/check-runs?per_page=100" --paginate \
    --jq '.check_runs[] | [.id, .name, .status, (.conclusion // ""), (.details_url // "")] | @tsv' 2>/dev/null)"; then
  no "the check runs of ${HEAD_SHA} could not be read"
fi

# Every run of this job for this commit except this workflow run's own; the highest check-run id is the newest created.
mine="$(printf '%s\n' "$runs" | awk -F'\t' -v n="$JOB_NAME" -v me="/actions/runs/${RUN_ID}/" \
  '$2 == n && index($5, me) == 0' | sort -t "$(printf '\t')" -k1,1n)"
if [ -z "$mine" ]; then no "no earlier run of '${JOB_NAME}' for ${HEAD_SHA}"; fi

# A run that is not finished blocks the reuse: its result is not known and may differ (for example a retarget run).
if printf '%s\n' "$mine" | awk -F'\t' '$3 != "completed" { found = 1 } END { exit !found }'; then
  no "a run of '${JOB_NAME}' for ${HEAD_SHA} is still queued or running"
fi

latest="$(printf '%s\n' "$mine" | tail -n 1)"
conclusion="$(printf '%s' "$latest" | cut -f4)"
id="$(printf '%s' "$latest" | cut -f1)"
if [ "$conclusion" != success ]; then
  no "the newest run of '${JOB_NAME}' for ${HEAD_SHA} (check run ${id}) ended ${conclusion:-without a conclusion}"
fi

# Which workflow run was it? details_url is .../actions/runs/<run>/job/<job>.
run="$(printf '%s' "$latest" | cut -f5 | sed -n 's#.*/actions/runs/\([0-9][0-9]*\)/.*#\1#p')"
[ -n "$run" ] || no "check run ${id} does not say which workflow run it belongs to"
if ! info="$(gh api "repos/${REPO}/actions/runs/${run}" \
    --jq '[.event, .name, ([.pull_requests[]? | "\(.number):\(.base.ref):\(.base.sha)"] | join(","))] | @tsv' 2>/dev/null)"; then
  no "workflow run ${run} could not be read"
fi
event="$(printf '%s' "$info" | cut -f1)"
name="$(printf '%s' "$info" | cut -f2)"
prs="$(printf '%s' "$info" | cut -f3)"
[ "$event" = pull_request ] || no "the earlier success (run ${run}) was a '${event}' run, not a pull_request run"
[ "$name" = "$WORKFLOW_NAME" ] || no "the earlier success (run ${run}) belongs to the workflow '${name}'"
case ",${prs}," in
  *",${PR_NUMBER}:${BASE_REF}:${BASE_SHA},"*) ;;   # quoted, so a branch name is never read as a pattern
  *) no "the earlier success (run ${run}) was not for pull request ${PR_NUMBER} on ${BASE_REF} at ${BASE_SHA} (it says: ${prs:-none})" ;;
esac

echo "::notice title=Edit only::this PR was edited (title or body, no base change) and '${JOB_NAME}' already succeeded for ${HEAD_SHA} on the same base (check run ${id}, run ${run}); nothing is run again."
out true
