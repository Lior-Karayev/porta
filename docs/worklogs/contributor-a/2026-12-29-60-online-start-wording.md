### 2026-12-29 · An online start does not say "Offline" (#60, PR289-F2)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026–2 Jan 2027) |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #60 (finding PR289-F2 only) |
| Work completed | While the first server answer is loading, S-02 shows the saved list with "Updating. Last updated: …". "Offline: last updated …" with Retry appears only after a load failed. A failure of an earlier user no longer stays after the user changes |
| Decisions | None new |
| Problems encountered | The Flutter SDK is not available in the agent's environment, so formatting, analysis and tests run in CI only |
| Review | See the PR |
| Tests performed | See the PR |
| Commits / PR | Branch `fix/60-online-start-wording` |
