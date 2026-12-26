### 2026-12-26 · P-F03.2: last findings on the address of the guest page

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 |
| Work completed | The low findings of the review of #250: the parts of the host name and the port are checked, a production test of `AppConfig.resolve`, the RFC 2606 comment, README wording. The PRD says that the demo of 30 Dec needs a debug build |
| Decisions | none new |
| Problems encountered | none |
| Tests performed | `dart format`, `flutter analyze` (no issues), `flutter test` |
| Commits / PR | branch `fix/95-invite-address-leftovers` |
