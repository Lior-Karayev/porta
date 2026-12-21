#!/usr/bin/env bash
# Release guard (AGENTS.md 4.1, the "Release guard" check of Flutter CI): the rules for a pull request into main.
# Run inside a checkout with the full history (fetch-depth 0), so origin/main and origin/develop exist.
#
# Heads that may enter main (and only from this repository, not from a fork):
#   develop        a full release: no extra rule here
#   hotfix/*       a hotfix: no extra rule here
#   release/v*     a selective release (Lior, 21 Dec 2026): a branch cut from main that carries only cherry-picked
#                  commits of develop. Four rules, each failing the check with its own message:
#     1. ancestry      the merge base of the head and the current main is the current main head (the branch is
#                      cut from, or has been refreshed on top of, the main that exists now)
#     2. traceability  every commit in main..head carries a "(cherry picked from commit X)" trailer (git
#                      cherry-pick -x) with X reachable from origin/develop; the only exceptions are commits
#                      listed by SHA (full, or at least 7 characters) in a "Backports" section of the PR body
#     3. migrations    the release's supabase/migrations file list is a prefix of develop's (the deploy plan fails an
#                      out-of-order migration, so a gap could never be filled later)
#     4. review        the PR body links an independent review report for the exact head SHA: a line starting with
#                      "Independent review" that holds a link (https URL or a .md path) and the full 40-hex head SHA.
#                      Lior's merge remains the approval; this only proves a review was recorded for this head.
# Reserved paths changed by the release are reported (advisory: Lior decides). No protection or ruleset is touched.
#
# env: HEAD_REF, HEAD_REPO, THIS_REPO, BASE_SHA (the event's base), HEAD_SHA (the PR head), PR_BODY,
#      GITHUB_STEP_SUMMARY (optional). Exit 0 = pass, 1 = fail.
set -uo pipefail

: "${HEAD_REF:?}" "${HEAD_REPO:?}" "${THIS_REPO:?}" "${BASE_SHA:?}" "${HEAD_SHA:?}"
PR_BODY="${PR_BODY:-}"
SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"
fail() { echo "::error title=$1::$2"; exit 1; }

# Bootstrap (D-73 migration order): before develop exists, main is the only long-lived branch, so the rule cannot
# apply yet. This block becomes inactive as soon as develop exists.
if [ -z "$(git ls-remote --heads origin develop)" ]; then
  echo "::notice title=Release guard (bootstrap)::develop does not exist yet; the release-branch rule starts once it does."
  exit 0
fi

kind=
case "${HEAD_REF}" in
  develop|hotfix/*) kind=plain ;;
  release/v*) kind=release ;;
  *) fail "Not a release or hotfix" "PRs into main must come from develop, hotfix/* or release/v*, not ${HEAD_REF}." ;;
esac
if [ "${HEAD_REPO}" != "${THIS_REPO}" ]; then
  fail "Fork branch" "PRs into main must come from a branch of ${THIS_REPO}, not ${HEAD_REPO}."
fi

if [ "$kind" = release ]; then
  git rev-parse --verify -q "origin/main^{commit}" >/dev/null || fail "Release guard" "origin/main is not available in this checkout."
  git rev-parse --verify -q "origin/develop^{commit}" >/dev/null || fail "Release guard" "origin/develop is not available in this checkout."
  main_head="$(git rev-parse origin/main)"

  # 1. Ancestry
  base="$(git merge-base "${main_head}" "${HEAD_SHA}" 2>/dev/null || true)"
  if [ "${base}" != "${main_head}" ]; then
    fail "Release branch is not on main" "The merge base of ${HEAD_REF} and main is ${base:-none}, but main is ${main_head}. Re-cut the branch from main, or refresh it on top of the current main."
  fi

  # 2. Cherry-pick traceability
  backports="$(printf '%s\n' "${PR_BODY}" | tr -d '\r' | awk '
    BEGIN { on = 0 }
    /^#+[[:space:]]+[Bb]ackports?[[:space:]]*$/ { on = 1; next }
    /^#+[[:space:]]/ { on = 0 }
    on { print }')"
  bad=""
  count=0
  while read -r commit; do
    [ -n "${commit}" ] || continue
    count=$((count + 1))
    msg="$(git log -1 --format=%B "${commit}")"
    from="$(printf '%s\n' "${msg}" | sed -n 's/.*(cherry picked from commit \([0-9a-f]\{40\}\)).*/\1/p' | tail -n 1)"
    if [ -n "${from}" ] && git merge-base --is-ancestor "${from}" origin/develop 2>/dev/null; then
      continue
    fi
    # listed in the Backports section by SHA (full, or at least 7 characters of it)?
    listed=0
    for token in $(printf '%s\n' "${backports}" | grep -oE '[0-9a-f]{7,40}' || true); do
      case "${commit}" in "${token}"*) listed=1; break ;; esac
    done
    [ "${listed}" = 1 ] && continue
    bad="${bad}
- ${commit:0:12} $(git log -1 --format=%s "${commit}" | cut -c1-80)${from:+ (cherry-pick source ${from:0:12} is not on develop)}"
  done < <(git rev-list "${main_head}..${HEAD_SHA}")
  if [ "${count}" = 0 ]; then
    fail "Empty release" "${HEAD_REF} has no commit beyond main."
  fi
  if [ -n "${bad}" ]; then
    fail "Commit without cherry-pick trailer" "Every commit of a release/v* branch must be a git cherry-pick -x of a develop commit, or be listed by SHA in a 'Backports' section of the PR body. Not traceable:${bad}"
  fi

  # 3. Migration order: the release's list is a prefix of develop's list
  rel_list="$(git ls-tree --name-only "${HEAD_SHA}" supabase/migrations/ 2>/dev/null | grep -E '\.sql$' | sort || true)"
  dev_list="$(git ls-tree --name-only origin/develop supabase/migrations/ 2>/dev/null | grep -E '\.sql$' | sort || true)"
  rel_n="$(printf '%s\n' "${rel_list}" | sed '/^$/d' | wc -l | tr -d ' ')"
  dev_prefix="$(printf '%s\n' "${dev_list}" | sed '/^$/d' | head -n "${rel_n}")"
  if [ "$(printf '%s\n' "${rel_list}" | sed '/^$/d')" != "${dev_prefix}" ]; then
    gap="$(diff <(printf '%s\n' "${rel_list}" | sed '/^$/d') <(printf '%s\n' "${dev_prefix}") | sed -n 's/^[<>] //p' | head -n 5 | tr '\n' ' ')"
    fail "Migration order" "The migrations of ${HEAD_REF} are not a prefix of develop's list (the deploy plan fails an out-of-order migration). First difference: ${gap}"
  fi

  # 4. Independent review report for this exact head
  review_ok=0
  while IFS= read -r line; do
    printf '%s\n' "${line}" | grep -qiE '^[[:space:]>*_-]*independent[[:space:]]+review[^:]*:' || continue
    printf '%s\n' "${line}" | grep -qE 'https?://[^[:space:])]+|[A-Za-z0-9_./-]+\.md' || continue
    printf '%s\n' "${line}" | grep -qF "${HEAD_SHA}" || continue
    review_ok=1
    break
  done < <(printf '%s\n' "${PR_BODY}" | tr -d '\r')
  if [ "${review_ok}" != 1 ]; then
    fail "No independent review for this head" "The PR body must have a line 'Independent review: <link to the report> <full head SHA ${HEAD_SHA}>'. The head changed or no review was recorded. Lior's merge is still the approval."
  fi
  echo "release/v* rules passed: ancestry, ${count} traceable commit(s), migration prefix (${rel_n} of $(printf '%s\n' "${dev_list}" | sed '/^$/d' | wc -l | tr -d ' ')), independent review recorded."
fi

reserved="$(git diff --name-only "${BASE_SHA}" HEAD | grep -E '^(AGENTS\.md|CLAUDE\.md|\.github/|docs/team/|docs/decisions/|docs/reviews/|supabase/migrations/|pubspec\.yaml|\.claude/skills/)' || true)"
if [ -n "${reserved}" ]; then
  echo "::warning title=Reserved paths in release::$(echo "${reserved}" | wc -l) reserved path(s) changed. Lior's approval is required; see the job summary."
fi
{
  echo "### Reserved paths in this release"
  if [ -n "${reserved}" ]; then echo "${reserved}" | sed 's/^/- /'; echo; echo "Lior's approval is required. This list is advisory: the guard does not fail on it."; else echo "None."; fi
} >> "${SUMMARY}"
exit 0
