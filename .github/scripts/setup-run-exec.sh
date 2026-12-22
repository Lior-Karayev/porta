#!/usr/bin/env bash
# Executes ONE reviewed setup run file (INF #185, P-F01.4 F014-8) with the connection string it is given.
#
#   1. lint: the allowlist check of setup-run.py; a file that fails is refused BEFORE any connection is made;
#   2. checksum: sha256 of the file; when EXPECT_SHA256 is set it must match (the file is the one that was classified);
#   3. the psql script is REBUILT from the parsed calls (never the file itself) and runs in ONE transaction:
#      run_begin, run_call per call, run_verify per verify call, run_finish (the ledger row). A failed verify or any
#      error rolls everything back and writes no ledger row. A file whose checksum is already in the ledger is a
#      reported no-op ("applied").
#   4. the output (the call results, never an argument) goes to the log; secrets are redacted from it.
#
# env: DB_URL (the credential of the role for this class of run: never printed), RUN_FILE (path relative to the current
#      directory, supabase/setup/runs/YYYYMMDD-<slug>.sql), GIT_SHA (40 hex), RUN_ID (digits), EXPECT_SHA256 (the checksum the
#      validate job pinned) and EXPECT_CLASS (routine or privileged: the credential this job holds), both required,
#      LOG_FILE (optional, default setup-run.log), GITHUB_OUTPUT, GITHUB_STEP_SUMMARY (optional).
# outputs (GITHUB_OUTPUT): state=run|applied, sha256=..., class=routine|privileged.  Exit 0 = done (run or no-op).
set -uo pipefail

: "${DB_URL:?}" "${RUN_FILE:?}" "${GIT_SHA:?}" "${RUN_ID:?}" "${EXPECT_SHA256:?}" "${EXPECT_CLASS:?}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PY="${PYTHON:-python3}"
LOG="${LOG_FILE:-setup-run.log}"
OUT="${GITHUB_OUTPUT:-/dev/null}"
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"
: > "$LOG"
fail() { echo "::error title=Setup run::$1"; echo "FAILED: $1" >> "$LOG"; exit 1; }
redact() { # never let a connection string or a password reach the log
  sed -E 's#(postgres(ql)?://)[^[:space:]"'"'"']+#\1[redacted]#g' | awk -v u="$DB_URL" 'BEGIN { n = length(u) } { if (n > 0) { while ((i = index($0, u)) > 0) { $0 = substr($0, 1, i - 1) "[redacted]" substr($0, i + n) } } print }'
}

case "$RUN_ID" in *[!0-9]*|'') fail "run id malformed" ;; esac
case "$GIT_SHA" in *[!0-9a-f]*) fail "git sha malformed" ;; esac
[ "${#GIT_SHA}" = 40 ] || fail "git sha malformed"

lint_json="$("$PY" -I "$HERE/setup-run.py" lint "$RUN_FILE" 2> "$LOG.lint")" || { cat "$LOG.lint" | tee -a "$LOG" >&2; fail "the run file is refused by the allowlist check"; }
rm -f "$LOG.lint"
class="$(printf '%s' "$lint_json" | "$PY" -I -c 'import json,sys; print(json.load(sys.stdin)["class"])')"
sha="$(printf '%s' "$lint_json" | "$PY" -I -c 'import json,sys; print(json.load(sys.stdin)["sha256"])')"
calls="$(printf '%s' "$lint_json" | "$PY" -I -c 'import json,sys; d=json.load(sys.stdin); print(len(d["calls"]), len(d["verifies"]))')"
[ "$sha" = "$(sha256sum "$RUN_FILE" | cut -d' ' -f1)" ] || fail "checksum mismatch inside the executor"
if [ "$EXPECT_SHA256" != "$sha" ]; then
  fail "the file changed after it was classified (expected ${EXPECT_SHA256:0:12}, found ${sha:0:12})"
fi
if [ "$EXPECT_CLASS" != "$class" ]; then
  fail "the file is $class but this job holds the $EXPECT_CLASS credential"
fi
{ echo "class=$class"; echo "sha256=$sha"; } >> "$OUT"
echo "Run file ${RUN_FILE}: class ${class}, sha256 ${sha}, calls and verifies: ${calls}" | tee -a "$LOG"

script="$(mktemp)"
trap 'rm -f "$script"' EXIT
"$PY" -I "$HERE/setup-run.py" sql "$RUN_FILE" "$sha" "$GIT_SHA" "$RUN_ID" > "$script" || fail "could not build the run script"

raw="$(mktemp)"
trap 'rm -f "$script" "$raw"' EXIT
PGCONNECT_TIMEOUT=20 psql "$DB_URL" -X -q -f "$script" > "$raw" 2>&1
rc=$?
redact < "$raw" | tee -a "$LOG"
if [ "$rc" != 0 ]; then
  { echo "### Setup run failed"; echo "File \`${RUN_FILE}\` (${class}): nothing was applied and no ledger row was written. See the log."; } >> "$SUMMARY"
  fail "the run failed and was rolled back (exit $rc)"
fi
state="$(sed -n 's/^STATE://p' "$raw" | tail -n 1)"
[ -n "$state" ] || fail "the run did not report a state"
echo "state=$state" >> "$OUT"
{
  echo "### Setup run: ${state}"
  echo "- file: \`${RUN_FILE}\` (${class})"
  echo "- sha256: \`${sha}\`"
  echo "- git sha: \`${GIT_SHA}\`"
  echo
  if [ "$state" = applied ]; then
    echo "A file with this checksum was applied before: nothing was run (the ledger refuses a repeat)."
  else
    echo "Results (call, then verify; no argument is shown):"; echo; echo '```'; grep -E '^[0-9]+ [a-z_]+: ' "$raw" || true; echo '```'
  fi
} >> "$SUMMARY"
echo "Done: ${state}"
exit 0
