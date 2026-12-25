### 2026-12-25 · P-F05.5: findings of the review of #256

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W4 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #64 |
| Work completed | S-06 now depends on the `ActivityHistory` interface, and only the composition root builds the reader (F3). The clean-up is connected in the Supabase build and at app start (part of F1). The copy is deleted when the user loses or changes the community (F2). Offline, a filter that matches nothing asks the server once (F4) |
| Decisions | none |
| Problems encountered | none |
| Not done yet | The server adapter in `buildSupabaseFeatures` (after `list_my_access_events()`), with the test that S-06 gets the cached reader; slice 2; the airplane-mode pass on a phone |
| Tests performed | `dart format`, `flutter analyze` (no issues), `flutter test` |
| Commits / PR | branch `fix/64-offline-activity-review` |
