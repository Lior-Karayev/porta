### 2026-12-24 · Review checks: visible progress, faster fallback, auto-merge changes

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | Claude Code · reviewing: `Gemini review` on the pull request; Lior merges |
| GitHub Issue | none (Lior's instruction of 24 Dec 2026; follow-up of #244) |
| Work completed | `Gemini review` shows "Review in progress" at once; a failing model is left for the next one without waiting; `Independent reviews` runs again when auto-merge is switched on or off (Gemini finding on #244, Medium 6) |
| Decisions | None new |
| Problems encountered | The review of #244 took 15 minutes, because a slow model was asked twice before the next one |
| Tests performed | `test_review_gates.py` (35 tests) and `ci-selftest.sh`, local |
| Commits / PR | Branch `fix/review-check-followups` |
