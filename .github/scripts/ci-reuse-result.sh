#!/usr/bin/env bash
# PR39-D2 (#116): a PR title or body edit fires the `edited` event too, and it used to re-run every job and put the
# required checks back to pending. A job calls this script first. It writes reuse=true to GITHUB_OUTPUT only when
#   - the event is a pull_request `edited` event WITHOUT a base change (a retarget always re-runs everything), and
#   - the same job already finished with the conclusion `success` for this head commit.
# Then the job reports success again at once, without repeating the work. In every other case (a failed, cancelled,
# skipped, missing or still running earlier result, a lookup error, any other event) it writes reuse=false and the job
# runs for real, so a failure is never hidden by an edit.
#
# env: EVENT_NAME, EVENT_ACTION, BASE_CHANGED (true when the event carries changes.base), REPO, HEAD_SHA, JOB_NAME,
#      GH_TOKEN (needs checks: read), GITHUB_OUTPUT. The GitHub CLI `gh` must be on the PATH.
set -uo pipefail

out() { echo "reuse=$1" >> "${GITHUB_OUTPUT:-/dev/null}"; }

if [ "${EVENT_NAME:-}" != pull_request ] || [ "${EVENT_ACTION:-}" != edited ] || [ "${BASE_CHANGED:-false}" = true ]; then
  out false
  exit 0
fi
: "${REPO:?}" "${HEAD_SHA:?}" "${JOB_NAME:?}"

if ! runs="$(gh api "repos/${REPO}/commits/${HEAD_SHA}/check-runs?per_page=100" --paginate \
    --jq '.check_runs[] | [.completed_at, .name, .status, (.conclusion // ""), (.id | tostring)] | @tsv' 2>/dev/null)"; then
  echo "::notice title=No earlier result::the check runs of ${HEAD_SHA} could not be read; the job runs in full."
  out false
  exit 0
fi

# The newest finished run of this job for this commit, whatever its conclusion; a running or queued one does not count.
latest="$(printf '%s\n' "$runs" | awk -F'\t' -v n="$JOB_NAME" '$2 == n && $3 == "completed" && $1 != ""' | sort | tail -n 1)"
if [ -z "$latest" ]; then
  echo "::notice title=No earlier result::no finished run of '${JOB_NAME}' for ${HEAD_SHA}; the job runs in full."
  out false
  exit 0
fi
conclusion="$(printf '%s' "$latest" | cut -f4)"
id="$(printf '%s' "$latest" | cut -f5)"
if [ "$conclusion" = success ]; then
  echo "::notice title=Edit only::this PR was edited (title or body, no base change) and '${JOB_NAME}' already succeeded for ${HEAD_SHA} (check run ${id}); nothing is run again."
  out true
else
  echo "::notice title=Earlier result was ${conclusion}::'${JOB_NAME}' did not succeed for ${HEAD_SHA} (check run ${id}); the job runs in full."
  out false
fi
