#!/usr/bin/env bash
# Log lint for a setup run (INF #185, F014-8 item 9): the log that is kept as an artifact must hold no secret. It fails when
# the file shows a connection string, a Supabase secret or service key, a JWT, or the word "password". A missing log is not an
# error here (the run may have stopped before it wrote one).
#   usage: setup-run-loglint.sh <log file>
set -uo pipefail
log="${1:?usage: setup-run-loglint.sh <log file>}"
[ -f "$log" ] || { echo "No log file to check."; exit 0; }
if grep -qiE 'postgres(ql)?://[^[:space:]]*:[^[:space:]]*@|sb_secret_|service_role|eyJ[A-Za-z0-9_-]{4,}\.eyJ|password|BACKUP_PASSPHRASE|SUPABASE_ACCESS_TOKEN' "$log"; then
  echo "::error title=Secret in the log::the setup run log matches the secret patterns; the log is withdrawn and must not be kept. Delete the artifact if it was uploaded."
  rm -f "$log"
  exit 1
fi
echo "Log lint: no secret pattern in the log."
