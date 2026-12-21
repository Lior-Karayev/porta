#!/usr/bin/env bash
# Log-safety lint for the deployment files (ENV-6): the repository is public, so its logs are too.
# usage: lint-deploy-logging.sh FILE...    exit 0 clean, 1 a pattern was found, 2 usage or a file
# or grep failed (never "clean" when a file could not be checked).
# Comment-only lines are ignored. This file lists the patterns, so it is not itself linted.
set -uo pipefail

[ "$#" -gt 0 ] || { echo "usage: $0 FILE..." >&2; exit 2; }

patterns=(
  # shell tracing: set -x, set -ex, set -e -x, set -o xtrace, set -eo xtrace, set -o errexit -o xtrace,
  # bash -x / bash -e -x / sh -ex / bash --debug
  '(^|[^[:alnum:]_-])set[[:space:]]+(-[a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*x'
  'set[[:space:]]+([^;&|#]*[[:space:]])?-[a-zA-Z]*o[[:space:]]+xtrace'
  '(^|[^[:alnum:]_])(bash|sh|dash|zsh)[[:space:]]+(-[-a-zA-Z]+[[:space:]]+)*-[a-zA-Z]*x'
  '--debug|--xtrace'
  # runner debug logging echoes every command and expanded value
  'ACTIONS_(STEP|RUNNER)_DEBUG'
  # PowerShell tracing and transcripts
  'Set-PSDebug|Start-Transcript'
  # echo or printf of a secret variable
  '(echo|printf)[^#|;}]*\$\{?(DB_URL|SUPABASE_ACCESS_TOKEN|BACKUP_PASSPHRASE)'
)

status=0
for file in "$@"; do
  if [ ! -r "$file" ] || [ ! -f "$file" ]; then
    echo "$file: cannot read the file, so it cannot be linted" >&2
    status=2
    continue
  fi
  for pattern in "${patterns[@]}"; do
    rc=0
    hits="$(grep -nE -- "$pattern" "$file")" || rc=$?
    if [ "$rc" -gt 1 ]; then
      echo "$file: grep failed (exit $rc) for pattern '$pattern'" >&2
      status=2
      continue
    fi
    # comment-only lines do not count
    hits="$(printf '%s\n' "$hits" | grep -vE '^[0-9]+:[[:space:]]*#' || true)"
    if [ -n "$hits" ]; then
      echo "$file: log-safety pattern '$pattern':" >&2
      printf '%s\n' "$hits" >&2
      [ "$status" = 2 ] || status=1
    fi
  done
done
exit "$status"
