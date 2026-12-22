#!/usr/bin/env bash
# One comment per execution on the tracking issue (INF #185, F014-8 item 9). No argument value, no secret: the file name, the
# class, the state, the checksum and the run page. Uses the workflow's GITHUB_TOKEN (issues: write for this job only).
#   usage: setup-run-record.sh <routine|privileged>
# env: GH_TOKEN, ISSUE (the tracking issue number), STATE (run|applied|empty), RUN_FILE, SHA256, OUTCOME (success|failure),
#      GITHUB_REPOSITORY, GITHUB_RUN_ID, GITHUB_SERVER_URL
set -uo pipefail
class="${1:?usage: setup-run-record.sh <routine|privileged>}"
: "${GH_TOKEN:?}" "${ISSUE:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_RUN_ID:?}"
case "$ISSUE" in *[!0-9]*|'') echo "::notice title=No tracking issue::SETUP_TRACKING_ISSUE is not a number; nothing is recorded."; exit 0 ;; esac
case "${RUN_FILE:-}" in supabase/setup/runs/*.sql) ;; *) echo "::error title=Record::unexpected file name"; exit 1 ;; esac
state="${STATE:-}"
[ -n "$state" ] || state="not completed"
result="${OUTCOME:-unknown}"
body="$(printf 'Setup run (%s): %s\n\n- file: `%s`\n- result: %s\n- sha256: `%s`\n- run: %s/%s/actions/runs/%s\n\nNo argument values are recorded here; the ledger (`porta_private.setup_runs`) holds the call results.\n' \
  "$class" "$state" "$RUN_FILE" "$result" "${SHA256:-unknown}" "${GITHUB_SERVER_URL:-https://github.com}" "$GITHUB_REPOSITORY" "$GITHUB_RUN_ID")"
gh issue comment "$ISSUE" -R "$GITHUB_REPOSITORY" --body "$body" > /dev/null || { echo "::warning title=Record::the tracking issue comment could not be posted"; exit 0; }
echo "Recorded on issue #${ISSUE}."
