### 2026-12-25 · P-F05.5 slice 1: the saved history on S-06

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W4 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #64 |
| Work completed | `ActivityCache` (one saved copy per account), `ActivityReader` (server first, the copy only when the server is unavailable), `ActivityCacheCleaner` (sign-out, change of user, app start), `SavedActivityMark` on S-06. A late answer for old filters no longer replaces a newer one |
| Decisions | none new. 100 events are saved, as Q-F055-2 recommends; Avishag has not confirmed the number yet |
| Problems encountered | A sign-out hook alone is not enough: no hook runs when the server ends a session, and an answer can arrive between the hook and the sign-out. The clean-up therefore also follows the session |
| Not done yet | The connection in the Supabase build (with the server function of P-F05.2), its composition test, slice 2 (S-04, after #87), the airplane-mode pass on a phone |
| Tests performed | `dart format`, `flutter analyze` (no issues), `flutter test` |
| Commits / PR | branch `feature/64-offline-activity-s06` |
