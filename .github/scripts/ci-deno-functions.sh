#!/usr/bin/env bash
# The "Deno tests (Edge Functions)" check (#113, #116; PR182-05, Lior 21 Dec 2026): format, lint and unit tests of every
# Edge Function folder under supabase/functions (or the folder given as $1), with Deno from the PATH.
#   - no function at all (no <function>/index.ts): the check passes with a notice, so a release branch without an Edge
#     Function is not red;
#   - an index.ts without a deno.json (a function that would be silently untested): fails;
#   - a function with a deno.json: deno fmt --check, deno lint and deno test --allow-read must pass, or the check fails.
# A missing function is never masked as a pass once one exists, and a failing test is never masked.
set -uo pipefail

root="${1:-supabase/functions}"
found=0
missing=0
failed=0
for d in "${root}"/*/; do
  [ -d "$d" ] || continue
  if [ ! -f "${d}deno.json" ]; then
    if [ -f "${d}index.ts" ]; then
      echo "::error title=Untested Edge Function::${d} has an index.ts but no deno.json"
      missing=1
    fi
    continue
  fi
  found=1
  echo "::group::${d}"
  if ! (cd "$d" && deno --version | head -1 && deno fmt --check && deno lint && deno test --allow-read); then
    echo "::error title=Edge Function check failed::${d}: deno fmt, lint or test failed"
    failed=1
  fi
  echo "::endgroup::"
done
[ "$missing" = 0 ] || exit 1
[ "$failed" = 0 ] || exit 1
if [ "$found" = 0 ]; then
  echo "::notice title=No Edge Function::no function with an index.ts exists under ${root} yet; nothing to test."
fi
exit 0
