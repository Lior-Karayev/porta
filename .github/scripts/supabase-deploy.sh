#!/usr/bin/env bash
# Controlled Supabase deployment for Porta (D-77). Used only by .github/workflows/supabase-deploy.yml,
# and always from the workflow's own commit on main, never from the release tag's tree (the tag
# supplies only supabase/). See the workflow header for the trust model.
#
#   release-check    the tag is a release on main's first-parent chain; prints its commit SHA
#   release-recheck  the same, and the tag must still point at EXPECT_SHA (required, never empty)
#   functions-check  validates the requested Edge Function names against supabase/functions/
#   plan             pending migrations vs. the target's history; blocks drift, out-of-order and
#                    destructive migrations
#   backup           schema, roles and data dump of the target before any change, encrypted
#   apply            apply the pending migrations
#   grant-plan-role  let the read-only plan role read the migration history (idempotent)
#   verify           nothing pending any more; writes verify.json even when it fails
#   functions        deploy the named Edge Functions (after verify)
#
# Environment: DB_URL (target Postgres URL, required except for release-check and functions-check),
# OUT_DIR (default deploy-out), FUNCTIONS (comma list, optional), SUPABASE_PROJECT_REF (for functions),
# BACKUP_PASSPHRASE (32+ characters; the backup refuses to run without it), PLAN_DRY_RUN (0 skips the
# CLI dry run, for the read-only role), EXPECT_PENDING (plan: the pending set that was shown for
# approval, comma separated, "none" for an empty set; a different or empty value stops the deploy),
# TAG and EXPECT_SHA (release-check, release-recheck).
# Runs on Linux (the CI runner of the Supabase deploy workflow). psql output is stripped of CR, so a
# local run with a Windows psql does not read "1<CR>" as another version (PR122-L1); only CI is supported.
# `supabase db push` always gets --skip-vault: CLI 3.6.0 would otherwise update Vault secrets from
# config.toml before the migrations, a change that is not in the plan Lior approves (PR122-F24).
# Exit codes: 0 ok, 2 usage, 3 destructive migration found, 4 history drift, out-of-order or changed
# plan, 5 verification failed, 6 the target's migration history cannot be read, 7 the destructive scan
# could not run, 8 backup passphrase missing or too short, 9 release check failed, 10 invalid
# Edge Function list.
#
# The backup covers the database only (schema, roles, data). It does not contain Storage objects or
# Edge Function code (that is in the release tag).
#
# The repository is public, so its logs are too: never enable xtrace here and never print DB_URL or
# another secret (ENV-6). psql errors name host and user, never the password.
set -euo pipefail

cmd="${1:-}"
MIG_DIR="${MIG_DIR:-supabase/migrations}"
OUT="${OUT_DIR:-deploy-out}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON="${PYTHON:-python3}"
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/stdout}"

# GitHub masks the whole connection string; the password alone (and its percent-decoded form) is
# masked as well, in case a tool prints it separately. Passwords under 12 characters are skipped: a
# mask would blank ordinary words in the log, and real ones (setup script: 16+) are longer.
mask_db_password() {
  local rest userinfo pass decoded p
  rest="${DB_URL#*://}"
  [ "$rest" != "$DB_URL" ] || return 0
  userinfo="${rest%@*}"
  [ "$userinfo" != "$rest" ] || return 0
  pass="${userinfo#*:}"
  [ "$pass" != "$userinfo" ] || return 0
  decoded="$(printf '%b' "${pass//%/\\x}")"
  for p in "$pass" "$decoded"; do
    if [ "${#p}" -ge 12 ] && [[ "$p" != *$'\n'* ]]; then echo "::add-mask::$p"; fi
  done
}

case "$cmd" in
  plan|backup|apply|verify|grant-plan-role)
    : "${DB_URL:?DB_URL must point at the target database}"
    mask_db_password
    mkdir -p "$OUT"
    ;;
  functions) mkdir -p "$OUT" ;;
esac

# Versions the target has applied. A fresh project has no history table yet: that means none.
# Any other failure (wrong URL, network, missing privilege) stops with exit 6 instead of looking
# like an empty history, which would list every migration as pending (ENV-3). pg_class is
# readable by every role, so the existence check itself needs no grant.
applied_versions() {
  local exists
  exists="$(psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c \
    "select count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'supabase_migrations' and c.relname = 'schema_migrations'")" \
    || { echo "::error title=Cannot read migration history::The target database did not answer (connection or credentials)" >&2; exit 6; }
  [ "${exists//$'\r'/}" = 1 ] || return 0
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c \
    "select version from supabase_migrations.schema_migrations order by version" | tr -d '\r' \
    || { echo "::error title=Cannot read migration history::supabase_migrations.schema_migrations exists but cannot be read (missing grant?). Recovery, once, by Lior in the SQL editor of the Porta project: grant usage on schema supabase_migrations to porta_plan; grant select on supabase_migrations.schema_migrations to porta_plan; then run the plan again. A deploy renews this grant itself after its apply step." >&2; exit 6; }
}

# Versions in this release, from the file names (<timestamp>_<name>.sql).
release_versions() {
  find "$MIG_DIR" -maxdepth 1 -name '*.sql' -printf '%f\n' | sed -E 's/^([0-9]+)_.*/\1/' | sort
}

# The tag must name a release commit on main's first-parent chain (every commit there is a
# reviewed merge result; the side commits of a merged PR branch are not), and the run must be
# dispatched from main so that this script is main's reviewed copy. Prints the commit SHA to
# GITHUB_OUTPUT as sha=<sha>. EXPECT_SHA: the SHA that validate approved; a tag moved since then fails.
release_check() {
  local tag="${TAG:?TAG must name the release tag}" ref="${GITHUB_REF:-}" sha fp
  # plan and deploy re-check against the SHA validate approved; an empty value would skip the check.
  if [ "${1:-}" = recheck ]; then : "${EXPECT_SHA:?EXPECT_SHA (the validated commit) must not be empty}"; fi
  [ "$ref" = refs/heads/main ] || { echo "::error title=Wrong ref::Dispatch with --ref main (got ${ref:-none})"; exit 9; }
  [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?$ ]] || { echo "::error title=Not a release tag::$tag"; exit 9; }
  git fetch --force --no-tags origin '+refs/heads/main:refs/remotes/origin/main' "+refs/tags/$tag:refs/tags/$tag" \
    || { echo "::error title=Cannot fetch::main or tag $tag is not available from origin"; exit 9; }
  sha="$(git rev-parse --verify "refs/tags/$tag^{commit}")" || { echo "::error title=No such tag::$tag"; exit 9; }
  fp="$(mktemp)"
  git rev-list --first-parent refs/remotes/origin/main > "$fp"
  if ! grep -qxF "$sha" "$fp"; then
    rm -f "$fp"
    echo "::error title=Not a release on main::$tag ($sha) is not on main's first-parent chain"
    exit 9
  fi
  rm -f "$fp"
  if [ -n "${EXPECT_SHA:-}" ] && [ "$sha" != "$EXPECT_SHA" ]; then
    echo "::error title=Tag moved::$tag pointed at $EXPECT_SHA when it was validated and points at $sha now"
    exit 9
  fi
  echo "sha=$sha" >> "${GITHUB_OUTPUT:-/dev/null}"
  echo "Release $tag = $sha" >> "$SUMMARY"
}

# Edge Function names from FUNCTIONS (comma separated). Each must be a plain directory name that
# exists in the release; anything else (a leading dash, spaces, an empty item) is refused, because
# the names reach the Supabase CLI as arguments. One name per line on stdout.
parse_functions() {
  local raw="${FUNCTIONS:-}" item fn seen=","
  [ -n "${raw//[[:space:]]/}" ] || return 0
  # A line break would end the list for `read` and silently drop every name after it (PR122-F25).
  if [[ "$raw" == *$'\n'* || "$raw" == *$'\r'* ]]; then
    echo "::error title=Invalid function list::the list contains a line break (use commas on one line)" >&2; return 10
  fi
  if [[ "$raw" =~ ^[[:space:]]*, || "$raw" =~ ,[[:space:]]*, || "$raw" =~ ,[[:space:]]*$ ]]; then
    echo "::error title=Invalid function list::empty item in '$raw'" >&2; return 10
  fi
  IFS=',' read -ra items <<< "$raw"
  for item in "${items[@]}"; do
    fn="${item#"${item%%[![:space:]]*}"}"
    fn="${fn%"${fn##*[![:space:]]}"}"
    [[ "$fn" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || { echo "::error title=Invalid function name::'$fn' (allowed: lowercase letters, digits, - and _; no leading - or _)" >&2; return 10; }
    [ -d "supabase/functions/$fn" ] || { echo "::error title=Unknown function::supabase/functions/$fn does not exist in this release" >&2; return 10; }
    case "$seen" in *",$fn,"*) echo "::error title=Duplicate function::$fn" >&2; return 10 ;; esac
    seen="$seen$fn,"
    printf '%s\n' "$fn"
  done
}

functions_check() {
  local list shown=none
  list="$(parse_functions)" || exit 10
  mkdir -p "$OUT"
  printf '%s' "$list" > "$OUT/functions.txt"
  [ -z "$list" ] || shown="$(paste -sd, - <<< "$list")"
  echo "Edge Functions to deploy: $shown" >> "$SUMMARY"
}

plan() {
  local list shown=none
  applied_versions > "$OUT/applied.txt"
  release_versions > "$OUT/release.txt"
  if [ -n "$(uniq -d "$OUT/release.txt")" ]; then
    echo "::error title=Duplicate migration version::$(uniq -d "$OUT/release.txt" | paste -sd, -)"
    exit 4
  fi
  # Drift: the target has a migration this release does not contain.
  comm -23 "$OUT/applied.txt" "$OUT/release.txt" > "$OUT/drift.txt"
  if [ -s "$OUT/drift.txt" ]; then
    echo "::error title=History drift::The target has migrations this release does not contain: $(paste -sd, "$OUT/drift.txt")"
    exit 4
  fi
  comm -13 "$OUT/applied.txt" "$OUT/release.txt" > "$OUT/pending.txt"
  # Out of order: a pending migration older than the newest applied one would run out of sequence.
  last_applied="$(tail -n 1 "$OUT/applied.txt")"
  if [ -n "$last_applied" ] && [ -s "$OUT/pending.txt" ] && [ "$(head -n 1 "$OUT/pending.txt")" \< "$last_applied" ]; then
    echo "::error title=Out-of-order migration::$(head -n 1 "$OUT/pending.txt") is older than the last applied $last_applied"
    exit 4
  fi
  # The set the reviewer saw before approving must be the set that is applied.
  if [ -n "${EXPECT_PENDING+x}" ]; then
    local now
    now="$(paste -sd, "$OUT/pending.txt")"
    now="${now:-none}"
    if [ -z "$EXPECT_PENDING" ]; then
      echo "::error title=Plan hand-off empty::EXPECT_PENDING is set but empty (the plan job passes a list, or none)"
      exit 4
    fi
    if [ "$now" != "$EXPECT_PENDING" ]; then
      echo "::error title=Plan changed::Pending '$now' differs from the plan shown for approval '$EXPECT_PENDING'"
      exit 4
    fi
  fi
  list="$(parse_functions)" || exit 10
  [ -z "$list" ] || shown="$(paste -sd, - <<< "$list")"
  # Statement-aware scan (destructive-scan.py): 0 clean, 1 findings, anything else = scan failed.
  : > "$OUT/destructive.txt"
  local v f rc out
  while read -r v; do
    [ -n "$v" ] || continue
    for f in "$MIG_DIR"/"${v}"_*.sql; do
      [ -e "$f" ] || { echo "::error title=Scan failed::no file for migration $v"; exit 7; }
      rc=0
      out="$("$PYTHON" "$SCRIPT_DIR/destructive-scan.py" "$f")" || rc=$?
      case "$rc" in
        0) ;;
        1) printf '%s\n' "$out" >> "$OUT/destructive.txt" ;;
        *) echo "::error title=Scan failed::the destructive-migration scan could not read $f (exit $rc)"; exit 7 ;;
      esac
    done
  done < "$OUT/pending.txt"
  {
    echo "### Deployment plan"
    echo "- Applied on target: $(wc -l < "$OUT/applied.txt"), in release: $(wc -l < "$OUT/release.txt"), pending: $(wc -l < "$OUT/pending.txt")"
    sed 's/^/  - pending: /' "$OUT/pending.txt"
    echo "- Edge Functions: $shown"
  } >> "$SUMMARY"
  if [ -s "$OUT/destructive.txt" ]; then
    echo "::error title=Destructive migration::Lior must approve this deploy himself (D-72). Findings: $(paste -sd';' "$OUT/destructive.txt")"
    exit 3
  fi
  if [ "${PLAN_DRY_RUN:-1}" != 0 ]; then
    supabase db push --remote="$DB_URL" --dry-run --skip-vault
  fi
}

# The dumps are encrypted before anything is uploaded. A missing or short passphrase stops the
# run before the first dump: a plaintext backup must never exist in a public run (ENV-6).
# AES-CBC has no integrity check of its own, so each encrypted dump is decrypted again and compared
# with the SHA-256 of the plaintext (backup.sha256) before the plaintext is removed.
backup() {
  local f want got pass="${BACKUP_PASSPHRASE:-}"
  if [ "${#pass}" -lt 32 ]; then
    echo "::error title=Backup passphrase::BACKUP_PASSPHRASE is missing or shorter than 32 characters"
    exit 8
  fi
  supabase db dump --remote="$DB_URL" -f "$OUT/schema.sql"
  supabase db dump --remote="$DB_URL" --role-only -f "$OUT/roles.sql"
  supabase db dump --remote="$DB_URL" --data-only --use-copy -f "$OUT/data.sql"
  : > "$OUT/backup.sha256"
  for f in schema roles data; do
    printf '%s  %s.sql\n' "$(sha256sum < "$OUT/$f.sql" | cut -d' ' -f1)" "$f" >> "$OUT/backup.sha256"
    openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -pass env:BACKUP_PASSPHRASE -in "$OUT/$f.sql" -out "$OUT/$f.sql.enc"
    want="$(grep " $f.sql\$" "$OUT/backup.sha256" | cut -d' ' -f1)"
    got="$(openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -pass env:BACKUP_PASSPHRASE -in "$OUT/$f.sql.enc" | sha256sum | cut -d' ' -f1)"
    [ "$want" = "$got" ] || { echo "::error title=Backup round trip::$f.sql.enc does not decrypt to the dump"; exit 8; }
    rm -f "$OUT/$f.sql"
  done
  ls -l "$OUT"
}

apply() {
  if [ -s "$OUT/pending.txt" ]; then
    supabase db push --remote="$DB_URL" --yes --skip-vault
  else
    echo "No pending migrations."
  fi
}

# The Edge Functions go last, after verify, so a failing function never hides which migrations
# were applied.
deploy_functions() {
  local fn list
  list="$(parse_functions)" || exit 10
  : > "$OUT/functions-result.txt"
  [ -n "$list" ] || { echo "No Edge Functions requested."; return 0; }
  : "${SUPABASE_PROJECT_REF:?Edge Functions need SUPABASE_PROJECT_REF}"
  while read -r fn; do
    # "--" ends the options: a name can never be read as a flag.
    if supabase functions deploy --remote="$SUPABASE_PROJECT_REF" --use-api --yes -- "$fn"; then
      echo "$fn ok" >> "$OUT/functions-result.txt"
    else
      echo "$fn failed" >> "$OUT/functions-result.txt"
      exit 1
    fi
  done <<< "$list"
}

# The read-only plan role (supabase-plan) may read the migration history. The table only exists
# after the first apply, and a first apply that fails midway must not leave the plan role without
# the grant (every later plan would exit 6 and the deploy job, which needs the plan, could never
# run again). The workflow runs this in its own step that always runs after Apply.
grant_plan_role() {
  psql "$DB_URL" -q -v ON_ERROR_STOP=1 -c "do \$\$ begin
    if exists (select from pg_roles where rolname = 'porta_plan')
       and to_regclass('supabase_migrations.schema_migrations') is not null then
      grant usage on schema supabase_migrations to porta_plan;
      grant select on supabase_migrations.schema_migrations to porta_plan;
    end if;
  end \$\$;"
}

# verify.json is written before the verdict, so the record shows what was applied even when
# something is still pending.
verify() {
  applied_versions > "$OUT/applied-after.txt"
  release_versions > "$OUT/release.txt"
  comm -13 "$OUT/applied-after.txt" "$OUT/release.txt" > "$OUT/still-pending.txt"
  comm -12 "$OUT/applied-after.txt" "$OUT/pending.txt" > "$OUT/applied-now.txt"
  printf '{"migrations_applied":[%s],"pending_after":%s}
'     "$(sed 's/.*/"&"/' "$OUT/applied-now.txt" | paste -sd, -)" "$(wc -l < "$OUT/still-pending.txt" | tr -d ' ')" > "$OUT/verify.json"
  if [ -s "$OUT/still-pending.txt" ]; then
    echo "::error title=Verification failed::Still pending after apply: $(paste -sd, "$OUT/still-pending.txt")"
    exit 5
  fi
  echo "Verified: nothing pending."
}

case "$cmd" in
  release-check) release_check ;;
  release-recheck) release_check recheck ;;
  functions-check) functions_check ;;
  plan) plan ;;
  backup) backup ;;
  apply) apply ;;
  grant-plan-role) grant_plan_role ;;
  verify) verify ;;
  functions) deploy_functions ;;
  *) echo "usage: $0 release-check|release-recheck|functions-check|plan|backup|apply|grant-plan-role|verify|functions" >&2; exit 2 ;;
esac
