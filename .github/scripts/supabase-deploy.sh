#!/usr/bin/env bash
# Controlled Supabase deployment for Porta (D-77). Used only by .github/workflows/supabase-deploy.yml.
#
#   supabase-deploy.sh plan     pending migrations vs. the target's history; blocks drift,
#                               out-of-order and destructive migrations
#   supabase-deploy.sh backup   schema, roles and data dump of the target before any change
#   supabase-deploy.sh apply    apply the pending migrations, then the named Edge Functions
#   supabase-deploy.sh verify   nothing pending any more, optional read-only smoke checks, record
#
# Environment: DB_URL (target Postgres URL, required), OUT_DIR (default deploy-out),
# FUNCTIONS (comma list, optional), SUPABASE_PROJECT_REF (for functions), BACKUP_PASSPHRASE
# (encrypts the dumps when set). Exit codes: 0 ok, 2 usage, 3 destructive migration found,
# 4 history drift or out-of-order migration, 5 verification failed.
set -euo pipefail

cmd="${1:-}"
: "${DB_URL:?DB_URL must point at the target database}"
MIG_DIR="${MIG_DIR:-supabase/migrations}"
OUT="${OUT_DIR:-deploy-out}"
mkdir -p "$OUT"

# Versions the target has applied. A fresh project has no history table yet: that means none.
applied_versions() {
  psql "$DB_URL" -Atq -v ON_ERROR_STOP=1 -c \
    "select version from supabase_migrations.schema_migrations order by version" 2>/dev/null || true
}

# Versions in this release, from the file names (<timestamp>_<name>.sql).
release_versions() {
  find "$MIG_DIR" -maxdepth 1 -name '*.sql' -printf '%f\n' | sed -E 's/^([0-9]+)_.*/\1/' | sort
}

# Statements that can lose data or weaken protection. A hit stops the deploy: Lior decides (D-72).
DESTRUCTIVE='\b(drop|truncate|delete[[:space:]]+from|alter[[:space:]]+column[[:space:]]+[^ ]+[[:space:]]+type|disable[[:space:]]+row[[:space:]]+level|no[[:space:]]+force[[:space:]]+row)\b'

plan() {
  applied_versions > "$OUT/applied.txt"
  release_versions > "$OUT/release.txt"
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
  : > "$OUT/destructive.txt"
  while read -r v; do
    [ -n "$v" ] || continue
    f="$(ls "$MIG_DIR"/"${v}"_*.sql)"
    # Comment lines are ignored; everything else is scanned case-insensitively.
    grep -v -E '^[[:space:]]*--' "$f" | grep -n -i -E "$DESTRUCTIVE" | sed "s|^|$(basename "$f"):|" >> "$OUT/destructive.txt" || true
  done < "$OUT/pending.txt"
  {
    echo "### Deployment plan"
    echo "- Applied on target: $(wc -l < "$OUT/applied.txt"), in release: $(wc -l < "$OUT/release.txt"), pending: $(wc -l < "$OUT/pending.txt")"
    sed 's/^/  - pending: /' "$OUT/pending.txt"
  } >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
  if [ -s "$OUT/destructive.txt" ]; then
    echo "::error title=Destructive migration::Lior must approve this deploy himself (D-72). Lines: $(paste -sd';' "$OUT/destructive.txt")"
    exit 3
  fi
  supabase db push --remote="$DB_URL" --dry-run
}

backup() {
  supabase db dump --remote="$DB_URL" -f "$OUT/schema.sql"
  supabase db dump --remote="$DB_URL" --role-only -f "$OUT/roles.sql"
  supabase db dump --remote="$DB_URL" --data-only --use-copy -f "$OUT/data.sql"
  if [ -n "${BACKUP_PASSPHRASE:-}" ]; then
    for f in schema roles data; do
      openssl enc -aes-256-cbc -pbkdf2 -salt -pass env:BACKUP_PASSPHRASE -in "$OUT/$f.sql" -out "$OUT/$f.sql.enc"
      rm -f "$OUT/$f.sql"
    done
  fi
  ls -l "$OUT"
}

apply() {
  if [ -s "$OUT/pending.txt" ]; then
    supabase db push --remote="$DB_URL" --yes
  else
    echo "No pending migrations."
  fi
  if [ -n "${FUNCTIONS:-}" ]; then
    : "${SUPABASE_PROJECT_REF:?Edge Functions need SUPABASE_PROJECT_REF}"
    IFS=',' read -ra fns <<< "$FUNCTIONS"
    for fn in "${fns[@]}"; do
      supabase functions deploy "$fn" --remote="$SUPABASE_PROJECT_REF" --use-api --yes
    done
  fi
}

verify() {
  applied_versions > "$OUT/applied-after.txt"
  release_versions > "$OUT/release.txt"
  comm -13 "$OUT/applied-after.txt" "$OUT/release.txt" > "$OUT/still-pending.txt"
  if [ -s "$OUT/still-pending.txt" ]; then
    echo "::error title=Verification failed::Still pending after apply: $(paste -sd, "$OUT/still-pending.txt")"
    exit 5
  fi
  # Optional read-only smoke checks: each file must succeed inside a read-only transaction.
  for f in supabase/tests/smoke/*.sql; do
    [ -e "$f" ] || continue
    { echo "begin transaction read only;"; cat "$f"; echo "rollback;"; } | psql "$DB_URL" -q -v ON_ERROR_STOP=1 >/dev/null \
      || { echo "::error title=Smoke check failed::$f"; exit 5; }
  done
  printf '{"migrations_applied":%s,"pending_after":0}\n' "$(comm -12 "$OUT/applied-after.txt" "$OUT/pending.txt" 2>/dev/null | wc -l)" > "$OUT/verify.json"
  echo "Verified: nothing pending."
}

case "$cmd" in
  plan) plan ;;
  backup) backup ;;
  apply) apply ;;
  verify) verify ;;
  *) echo "usage: $0 plan|backup|apply|verify" >&2; exit 2 ;;
esac
