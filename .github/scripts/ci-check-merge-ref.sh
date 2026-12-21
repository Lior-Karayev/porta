#!/usr/bin/env bash
# PR39-D3 (#116): for a pull request, actions/checkout builds the tree from refs/pull/N/merge. Right after a base
# retarget (an `edited` event) that ref can still be the merge with the OLD base. This script, run right after the
# checkout, compares the checked-out merge commit with the event: its second parent must be the head commit of the PR
# and its first parent must be the base commit of the event or the current tip of the base branch. Otherwise the
# tree is stale, the script fails with a message, and only a new event takes a fresh merge ref (a push, a PR edit, or closing and reopening the PR): re-running the job reuses the same stale ref (PR182-03).
#
# It reads the raw commit object, so it also works in a shallow clone (fetch-depth 1 grafts the parents away for
# git rev-parse). Does nothing outside pull_request events.
#
# env: EVENT_NAME, HEAD_SHA (pull_request.head.sha), BASE_SHA (pull_request.base.sha), BASE_REF (pull_request.base.ref).
# Run inside the checked-out repository; `origin` must be the repository (actions/checkout sets it).
set -uo pipefail

[ "${EVENT_NAME:-}" = pull_request ] || { echo "Not a pull request: the merge ref is not used."; exit 0; }
: "${HEAD_SHA:?}" "${BASE_SHA:?}" "${BASE_REF:?}"

parents="$(git cat-file -p HEAD | sed -n 's/^parent //p')"
first="$(printf '%s\n' "$parents" | sed -n 1p)"
second="$(printf '%s\n' "$parents" | sed -n 2p)"

if [ -z "$second" ]; then
  # Not a merge commit: GitHub did not need one (for example the head already contains the base). The tree must be the head.
  if [ "$(git rev-parse HEAD)" = "$HEAD_SHA" ]; then echo "The checkout is the PR head itself."; exit 0; fi
  echo "::error title=Stale checkout::HEAD is neither a merge commit nor the PR head ${HEAD_SHA}. A job re-run reuses the same merge ref: push a commit, or edit or close and reopen the PR, to get a fresh one."
  exit 1
fi
if [ "$second" != "$HEAD_SHA" ]; then
  echo "::error title=Stale merge ref::the merge commit's PR parent is ${second}, the PR head is ${HEAD_SHA}. A job re-run reuses the same merge ref: push a commit, or edit or close and reopen the PR, to get a fresh one."
  exit 1
fi
tip="$(git ls-remote origin "refs/heads/${BASE_REF}" 2>/dev/null | cut -f1)"
if [ "$first" = "$BASE_SHA" ] || { [ -n "$tip" ] && [ "$first" = "$tip" ]; }; then
  echo "The merge ref matches the PR head and the base ${BASE_REF}."
  exit 0
fi
echo "::error title=Stale merge ref::the merge commit's base parent is ${first}; the event's base is ${BASE_SHA} and the tip of ${BASE_REF} is ${tip:-unknown}. The checkout was made against an older base; a job re-run reuses the same merge ref, so push a commit, or edit or close and reopen the PR, to get a fresh one."
exit 1
