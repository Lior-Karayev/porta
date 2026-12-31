### 2026-12-29 · P-F04.2 server slice: the status of an invitation (#59)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026–2 Jan 2027); the feature is due in W3 |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #59 |
| Work completed | `get_invitation_status`, the shared decision `guest_access_state` and the Edge Function `invitation-status`; contract §19; the fix requests PR272-F1 to F3 |
| Decisions | None new. A recurring permission has no answer ("could not check") until P-F02.4, instead of a wrong one |
| Problems encountered | The Supabase stack cannot run in the agent's environment: the SQL was tested on plain PostgreSQL 17 and in CI, and the function with a stubbed database |
| Review | See the PR |
| Tests performed | See the PR |
| Commits / PR | Branch `feature/59-invitation-status` |
