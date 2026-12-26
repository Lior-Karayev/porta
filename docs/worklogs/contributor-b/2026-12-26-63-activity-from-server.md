### 2026-12-26 · P-F05.2: the Activity screen reads from the server

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W3 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #63 (also PR258-F1 and PR258-F2 of #64) |
| Work completed | The Supabase build reads the history from `list_my_access_events()` and keeps the saved copy; the demo SQL file; `DemoAccessEventRecorder` moved to `domain/`; contract and PRD wording from the review of #270 |
| Decisions | none new |
| Problems encountered | The Activity tab stays a placeholder in the Supabase build until permissions are wired (#87) |
| Tests performed | `dart format`, `flutter analyze`, `flutter test`; `supabase_activity_test.dart` on the local stack with sign-in, after the demo file ran twice |
| Commits / PR | branch `feature/63-activity-from-server` |
