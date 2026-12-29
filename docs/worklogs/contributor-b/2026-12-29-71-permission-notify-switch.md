### 2026-12-29 · P-F05.4 slice 2: the notification switch of one permission on the server

| Field | Value |
|---|---|
| Sprint | Sprint 3 (27 Dec 2026 – 9 Jan 2027), reserve feature |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #71 |
| Work completed | `set_notify_on_entry(uuid, boolean)`; the method of Daniel's permission adapter; the switch on S-04 is shown in the Supabase build and reads the permission again after a failed save; contract, error codes and role matrix |
| Decisions | Q-F054-3: Daniel agreed (29 Dec, by e-mail) that Avishag writes the function. No new decision |
| Problems encountered | A change whose answer is lost may still be stored, so S-04 no longer keeps the old value without asking the server |
| Tests performed | pgTAP `48_`, `91_`, `97_` and the whole suite; `flutter test`, `flutter analyze`, `dart format`; `supabase_permissions_test.dart` on the local stack with two sign-ins. Not checked on a phone |
| Left for the next PR | Android's own notification setting on S-12 (AC-06.59) |
| Commits / PR | branch `feature/71-permission-notify-switch` |
