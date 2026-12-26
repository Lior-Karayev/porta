### 2026-12-26 · P-F03.2: what was left of the reviews of #268 and #269

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 |
| Work completed | PR269-F1, F2, F4, F5: a very long port and a dot after the host name are refused; README. PR250 C5: the share test takes the link out of the message. PR268 C1, C2, F1, F2, F3, F5 to F7: CONTRACTS §15.2 and §17, the migrations README, SETUP_DECISIONS, and a test of every stored grant on `invitations` |
| Decisions | none new. Correction of the entry for #269: the demo of 30 Dec needs a debug build **or** a real Firebase Hosting address |
| Problems encountered | none |
| Tests performed | `dart format`, `flutter analyze`, `flutter test`, pgTAP |
| Still open | PR269-F3 (one sentence in PRD §11 on `example.com`, `.net` and `.org`), PR268 F4 (needs the cancel RPC, #60), and the end-to-end check after #86 and #87 |
| Commits / PR | branch `fix/95-invite-port-and-docs` |
