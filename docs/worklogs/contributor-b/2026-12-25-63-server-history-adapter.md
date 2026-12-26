### 2026-12-25 · P-F05.2: the app can read the activity history from the server

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W3 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #63 |
| Work completed | `SupabaseAccessEventRepository` over the port `AccessEventListPort` (`list_my_access_events()`); `AccessEvent.requestedGateName`; a row of S-06 shows the gate name that came with the event and never a gate ID. The review fixes PR219-01 to 09 are in the text of the P-F05.2 PRD |
| Decisions | none new. The adapter is **not wired** in `buildSupabaseFeatures` yet: without the server function, the Activity screen could only show an error |
| Problems encountered | The server part waits for #85, #93 and #94 |
| Tests performed | `dart format`, `flutter analyze` (no issues), `flutter test`. No test against a real server, because the function does not exist yet |
| Commits / PR | branch `feature/63-server-history-adapter` |
