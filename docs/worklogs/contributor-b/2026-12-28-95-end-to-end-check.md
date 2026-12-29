### 2026-12-28 · P-F03.2: end-to-end check of the invitation link

| Field | Value |
|---|---|
| Sprint | Sprint 3 (27 Dec 2026 – 9 Jan 2027) |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 |
| Work completed | The check of S-03, S-05 and S-04 on `develop` with the permission adapter of #87; PR290-F1 to F6 and the header of the integration test, which now creates through the app's adapter; README says which server features are wired |
| Decisions | none |
| Problems encountered | In a browser the offline banner is always shown (known since #290); the flow works in spite of it |
| Tests performed | On `16bb6fc`, a debug web build against the local stack: create, share screen, QR, and the same link on a second device. Integration test 4 passed; pgTAP 1,529; `flutter test` 1,709 passed, 42 skipped. Unverified: Android (share sheet, clipboard), the hosted project, scanning the QR with a phone |
| Commits / PR | branch `fix/95-end-to-end-check` |
