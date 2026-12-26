### 2026-12-26 · P-F05: review fixes of the Activity wiring

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W3 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #63, #64 (findings of the two reviews of #273) |
| Work completed | The saved history of a removed resident is deleted, and an old copy is deleted at app start; the integration test accepts only a local stack; the demo file checks the seed account; contract wording |
| Decisions | none; the two rules for the caller of `record_gate_receipt` stand by the Project Director's review of #273 |
| Problems encountered | none |
| Tests performed | `dart format`, `flutter analyze`, `flutter test`; `supabase_activity_test.dart` on the local stack |
| Commits / PR | branch `fix/63-activity-review-fixes` |
