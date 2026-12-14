#!/usr/bin/env bash
# Decides whether this run must treat the repository as a Flutter app, and enforces the strict rule.
#
# Rule (LIO-25, Lior's decision 2):
#   * Neither `main` nor this checkout has a pubspec.yaml  -> documentation-only phase: pass with a notice, run nothing else.
#   * `main` has a pubspec.yaml, or this checkout has one   -> the app exists. A missing pubspec.yaml,
#     or a missing / empty test/ folder (no *_test.dart file), FAILS the job.
#
# Writes `app=true|false` to $GITHUB_OUTPUT. Exits non-zero when the strict rule is violated.
set -euo pipefail

main_has_pubspec=false
if git fetch --quiet --depth=1 origin main 2>/dev/null; then
  if git cat-file -e FETCH_HEAD:pubspec.yaml 2>/dev/null; then
    main_has_pubspec=true
  fi
else
  echo "::warning title=Cannot read main::Could not fetch origin/main, so the 'main already has an app' check could not run. Falling back to this checkout only."
fi

here_has_pubspec=false
[ -f pubspec.yaml ] && here_has_pubspec=true

if [ "$main_has_pubspec" = false ] && [ "$here_has_pubspec" = false ]; then
  echo "app=false" >> "$GITHUB_OUTPUT"
  echo "::notice title=Flutter CI skipped::Neither main nor this branch has a pubspec.yaml yet, so there is no Flutter app to check (documentation-only phase)."
  exit 0
fi

echo "app=true" >> "$GITHUB_OUTPUT"

if [ "$here_has_pubspec" = false ]; then
  echo "::error title=pubspec.yaml missing::main already has a Flutter app (pubspec.yaml), but this branch has none. Update the branch from main, or restore pubspec.yaml."
  exit 1
fi

if ! find test -type f -name '*_test.dart' 2>/dev/null | grep -q .; then
  echo "::error title=No tests::The app exists, so test/ must exist and contain at least one *_test.dart file. It is missing or empty."
  exit 1
fi

echo "Flutter app detected (main has pubspec: $main_has_pubspec; this branch has pubspec: $here_has_pubspec); strict checks apply."
