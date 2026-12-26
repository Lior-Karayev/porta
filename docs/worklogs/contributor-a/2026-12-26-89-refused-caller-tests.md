### 2026-12-26 · P-F02 refused-caller tests (#89)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #89 |
| Work completed | The AC-01.12 test now also calls `createRecurringPermission` and `setNotifyOnEntry` for every refused caller, and checks that the notification flag did not change. Damaged storage was already handled and tested |
| Decisions | none |
| Problems encountered | none |
| Tests performed | Flutter is not installed in the agent's environment; format, analysis and tests are left to CI |
| Commits / PR | Branch `fix/89-refused-caller-tests` |
