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
#                      cut from, or has been REBASED onto, the main that exists now: a merge commit of main into the
#                      branch, which "Update branch" makes, has no trailer and turns the guard red by design)
#     2. traceability  every commit in main..head carries a "(cherry picked from commit X)" trailer (git
#                      cherry-pick -x) with X reachable from origin/develop; the only exceptions are commits
#                      listed by SHA (full, or at least 7 characters) in a "Backports" section of the PR body.
#                      Every exempted commit is named (SHA and subject) in a ::warning and in the job summary, with
#                      an advisory patch-id comparison for the reviewer (a trailer proves a claim, not the content).
#     3. migrations    supabase/migrations as (blob id, name) entries: main's entries are a prefix of the release's,
#                      and the release's are a prefix of develop's. So nothing of main is deleted or edited, nothing is
#                      skipped (the deploy plan fails an out-of-order migration), and nothing differs from develop.
#     4. review        the PR body links an independent review report for the exact head SHA: a line starting with
#                      "Independent review" that holds a link (https URL or a .md path) and the full 40-hex head SHA
#                      (not part of a longer hex string). Lior's merge remains the approval; this only proves a review
#                      was recorded for this head.
#   The PR body is read at run time (PR_NUMBER and GH_TOKEN with pull-requests: read), so an old run that is re-run does
#   not use an old body; HTML comments and fenced code blocks are removed before the Backports section and the review
#   line are parsed (what a reader cannot see does not count). Without PR_NUMBER the PR_BODY variable is used (tests).
# Reserved paths changed by the release are reported (advisory: Lior decides). No protection or ruleset is touched.
#
# env: HEAD_REF, HEAD_REPO, THIS_REPO, BASE_SHA (the event's base), HEAD_SHA (the PR head), PR_NUMBER + GH_TOKEN (live
#      body) or PR_BODY, GITHUB_STEP_SUMMARY (optional). Exit 0 = pass, 1 = fail.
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

# The visible text of the PR body: no HTML comment (an unclosed one hides the rest, as a renderer does), no fenced code.
visible_body() {
  printf '%s\n' "$1" | tr -d '\r' \
    | perl -0777 -pe 's/<!--.*?-->//gs; s/<!--.*\z//s' \
    | awk '/^[[:space:]]*(```|~~~)/ { fence = !fence; next } !fence { print }'
}

if [ "$kind" = release ]; then
  git rev-parse --verify -q "origin/main^{commit}" >/dev/null || fail "Release guard" "origin/main is not available in this checkout."
  git rev-parse --verify -q "origin/develop^{commit}" >/dev/null || fail "Release guard" "origin/develop is not available in this checkout."
  main_head="$(git rev-parse origin/main)"

  # The PR body, read now
  if [ -n "${PR_NUMBER:-}" ]; then
    if ! PR_BODY="$(gh api "repos/${THIS_REPO}/pulls/${PR_NUMBER}" --jq '.body // ""' 2>/dev/null)"; then
      fail "Release guard" "The body of pull request ${PR_NUMBER} could not be read (needs pull-requests: read); a release is never judged on an old body."
    fi
  fi
  body="$(visible_body "${PR_BODY}")"

  # 1. Ancestry
  base="$(git merge-base "${main_head}" "${HEAD_SHA}" 2>/dev/null || true)"
  if [ "${base}" != "${main_head}" ]; then
    fail "Release branch is not on main" "The merge base of ${HEAD_REF} and main is ${base:-none}, but main is ${main_head}. Re-cut the branch from main, or rebase it onto the current main (a merge of main into the branch has no cherry-pick trailer and fails rule 2)."
  fi

  # 2. Cherry-pick traceability
  backports="$(printf '%s\n' "${body}" | awk '
    BEGIN { on = 0 }
    /^#+[[:space:]]+[Bb]ackports?[[:space:]]*$/ { on = 1; next }
    /^#+[[:space:]]/ { on = 0 }
    on { print }')"
  bad=""
  exempt=""
  count=0
  while read -r commit; do
    [ -n "${commit}" ] || continue
    count=$((count + 1))
    msg="$(git log -1 --format=%B "${commit}")"
    from="$(printf '%s\n' "${msg}" | sed -n 's/.*(cherry picked from commit \([0-9a-f]\{40\}\)).*/\1/p' | tail -n 1)"
    subject="$(git log -1 --format=%s "${commit}" | cut -c1-80)"
    if [ -n "${from}" ] && git merge-base --is-ancestor "${from}" origin/develop 2>/dev/null; then
      # advisory: does the commit change what its source changed? (a forged trailer cannot be detected by name alone)
      p1="$(git show "${commit}" | git patch-id --stable | cut -d' ' -f1)"
      p2="$(git show "${from}" | git patch-id --stable | cut -d' ' -f1)"
      if [ "${p1}" = "${p2}" ]; then same="same patch"; else same="DIFFERS from its source (conflict resolution, or not the claimed content: reviewer to check)"; fi
      patchrows="${patchrows:-}
| ${commit:0:12} | ${from:0:12} | ${same} | ${subject} |"
      continue
    fi
    # listed in the Backports section by SHA (full, or at least 7 characters of it)?
    listed=0
    for token in $(printf '%s\n' "${backports}" | grep -oE '[0-9a-f]{7,40}' || true); do
      case "${commit}" in "${token}"*) listed=1; break ;; esac
    done
    if [ "${listed}" = 1 ]; then
      exempt="${exempt}
- ${commit} ${subject}"
      continue
    fi
    bad="${bad}
- ${commit:0:12} ${subject}${from:+ (cherry-pick source ${from:0:12} is not on develop)}"
  done < <(git rev-list "${main_head}..${HEAD_SHA}")
  if [ "${count}" = 0 ]; then
    fail "Empty release" "${HEAD_REF} has no commit beyond main."
  fi
  if [ -n "${bad}" ]; then
    fail "Commit without cherry-pick trailer" "Every commit of a release/v* branch must be a git cherry-pick -x of a develop commit, or be listed by SHA in a visible 'Backports' section of the PR body (not inside an HTML comment or a code block). Not traceable:${bad}"
  fi
  {
    echo "### Release branch traceability"
    echo "${count} commit(s) in main..${HEAD_REF}."
    if [ -n "${patchrows:-}" ]; then
      echo; echo "Cherry-picks (advisory patch-id comparison with the source commit):"; echo
      echo "| commit | source on develop | content |"; echo "|---|---|---|"; echo "${patchrows#$'\n'}"
    fi
    if [ -n "${exempt}" ]; then
      echo; echo "**Exempted by the Backports section of the PR body** (not cherry-picks from develop):"; echo "${exempt#$'\n'}"
    fi
  } >> "${SUMMARY}"
  if [ -n "${exempt}" ]; then
    echo "::warning title=Backport exemptions::$(printf '%s' "${exempt}" | sed '/^$/d' | wc -l | tr -d ' ') commit(s) are exempt from the cherry-pick rule through the Backports section of the PR body and need a reviewer's eye:$(printf '%s' "${exempt}" | tr '\n' ';')"
  fi
  if printf '%s' "${patchrows:-}" | grep -q 'DIFFERS'; then
    echo "::notice title=Cherry-pick content::at least one cherry-picked commit differs from its source (see the job summary); expected after a conflict resolution."
  fi

  # 3. Migration order: (blob id, name) entries. main's are a prefix of the release's, the release's a prefix of develop's.
  entries() { git ls-tree -r "$1" -- supabase/migrations/ 2>/dev/null | awk -F'\t' '{ split($1, a, " "); print $2 " " a[3] }' | grep -E '\.sql ' | LC_ALL=C sort; }
  main_list="$(entries "${main_head}")"
  rel_list="$(entries "${HEAD_SHA}")"
  dev_list="$(entries origin/develop)"
  prefix_of() { # <short list> <long list>: is the first list the leading part of the second?
    local n
    n="$(printf '%s\n' "$1" | sed '/^$/d' | wc -l | tr -d ' ')"
    [ "$(printf '%s\n' "$1" | sed '/^$/d')" = "$(printf '%s\n' "$2" | sed '/^$/d' | head -n "${n}")" ]
  }
  if ! prefix_of "${main_list}" "${rel_list}"; then
    gap="$(diff <(printf '%s\n' "${main_list}" | sed '/^$/d') <(printf '%s\n' "${rel_list}" | sed '/^$/d') | sed -n 's/^< //p' | head -n 3 | tr '\n' ';')"
    fail "Migration of main changed" "A migration that is on main is missing from ${HEAD_REF} or has other content (name and blob id are compared): ${gap}"
  fi
  if ! prefix_of "${rel_list}" "${dev_list}"; then
    gap="$(diff <(printf '%s\n' "${rel_list}" | sed '/^$/d') <(printf '%s\n' "${dev_list}" | sed '/^$/d' | head -n "$(printf '%s\n' "${rel_list}" | sed '/^$/d' | wc -l | tr -d ' ')") | sed -n 's/^[<>] //p' | head -n 4 | tr '\n' ';')"
    fail "Migration order" "The migrations of ${HEAD_REF} are not a prefix of develop's list, by name and content (the deploy plan fails an out-of-order migration). First difference: ${gap}"
  fi

  # 4. Independent review report for this exact head
  review_ok=0
  while IFS= read -r line; do
    printf '%s\n' "${line}" | grep -qiE '^[[:space:]>*_-]*independent[[:space:]]+review[^:]*:' || continue
    printf '%s\n' "${line}" | grep -qE 'https?://[^[:space:])]+|[A-Za-z0-9_./-]+\.md' || continue
    printf '%s\n' "${line}" | grep -qE "(^|[^0-9A-Fa-f])${HEAD_SHA}([^0-9A-Fa-f]|\$)" || continue
    review_ok=1
    break
  done < <(printf '%s\n' "${body}")
  if [ "${review_ok}" != 1 ]; then
    fail "No independent review for this head" "The visible PR body must have a line 'Independent review: <link to the report> <full head SHA ${HEAD_SHA}>' (not inside a comment or a code block). The head changed or no review was recorded. Lior's merge is still the approval."
  fi
  echo "release/v* rules passed: ancestry, ${count} traceable commit(s), migrations (main $(printf '%s\n' "${main_list}" | sed '/^$/d' | wc -l | tr -d ' ') = prefix of release $(printf '%s\n' "${rel_list}" | sed '/^$/d' | wc -l | tr -d ' ') = prefix of develop $(printf '%s\n' "${dev_list}" | sed '/^$/d' | wc -l | tr -d ' ')), independent review recorded."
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
