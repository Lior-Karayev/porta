### 2026-12-31 · Follow-ups of the guest page review: tests and documents (#306)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026–2 Jan 2027) |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #306, findings F5, F6, F7, F13 to F16 |
| Work completed | Stricter tests of the security headers, the forbidden calls, a hidden page and the back/forward cache; the lock file; the message key of the static failure block; the token in the browser history as an accepted limit |
| Decisions | None new. That the link stays in the history was accepted in the review of #303 and is now written down |
| Problems encountered | F12 is left out: `config/` is reserved content, so it needs its own PR for Lior. The Flutter SDK is not available in the agent's environment, so `guest_page_test.dart` runs only in CI |
| Review | None yet; see the PR |
| Tests performed | See the PR for counts and SHA |
| Commits / PR | Branch `fix/306-guest-page-followups` |
