### 2026-12-24 · Start the review checks without `pull_request_target`

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | Claude Code · reviewing: none yet; Lior merges |
| GitHub Issue | none (Lior's instruction of 24 Dec 2026; follow-up of #241) |
| Work completed | `Independent reviews` now starts from Flutter CI, comments, a daily run and by hand; Flutter CI also runs when a draft is marked ready |
| Decisions | None new. The GitHub default that blocks `pull_request_target` on public repositories stays in place |
| Problems encountered | The first live run of `Independent reviews` failed to start because of that default. `Gemini review` worked: it passed #237 and blocked a planted defect in #243 with a score of 25 |
| Tests performed | `test_review_gates.py` (34 tests) and `ci-selftest.sh`, local; read-only run of the `reviews` command on open pull requests |
| Commits / PR | Branch `fix/review-check-triggers` |
