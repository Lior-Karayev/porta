### 2026-12-25 · Community membership screens (#56, P-F01.3 app part)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Orca bot, Claude Code) · reviewing: `porta-project-director` |
| GitHub Issue | #56 |
| Work completed | Join with a community code, Pending, Rejected and Removed states on S-01, cancel, administrator approval on S-08, Supabase adapter and local fake, session re-read on app resume and after a refused gate list. Client codes added to CONTRACTS.md §7.1. |
| Decisions | None. |
| Problems encountered | A router redirect did not close S-08 when it was opened on top of Settings and the administrator role was lost; the route now checks the role itself. |
| Tests performed | `flutter analyze` and `flutter test`; see the PR for the result and the head. The local-stack integration tests (`test/integration/supabase_membership_test.dart`) were not run. No device run. |
| Commits / PR | Branch `feature/56-pf013-app` |
