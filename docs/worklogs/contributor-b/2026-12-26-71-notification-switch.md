### 2026-12-26 · P-F05.4 slice 1: the global notification switch on the server

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), reserve feature started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #71 |
| Work completed | `get_entry_notifications()` and `set_entry_notifications(boolean)`; the app's adapter; S-12 shows a position only for a confirmed value; contract, error codes and role matrix |
| Decisions | none new; Q-F054-2 (submission week) and Q-F054-3 (`set_notify_on_entry`) stay open |
| Problems encountered | A save whose answer is lost may still be stored, so S-12 reads the value again after a failed save and shows no position without an answer |
| Tests performed | pgTAP, `flutter test`, `flutter analyze`, `dart format`; `supabase_notification_settings_test.dart` on the local stack with sign-in |
| Commits / PR | branch `feature/71-notification-preferences` |
