### 2026-12-29 · P-F03.2: demo script on Android emulators

| Field | Value |
|---|---|
| Sprint | Sprint 3 (27 Dec 2026 – 9 Jan 2027) |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95, #62 |
| Work completed | The demo script of the P-F03.2 PRD on two Android 9 emulators against the local stack; PR291-F2 to F5 |
| Decisions | none |
| Problems encountered | The emulators ran without hardware acceleration, so the app was slow; that says nothing about its speed on a phone |
| Tests performed | On `c7cdb06`, debug build: create, share sheet, clipboard, QR (decoded from the screenshot), the same link on the second emulator, one digest and no token in the table, `link_for` refused for the administrator. Unverified: a real phone, scanning the QR with a camera, the hosted project |
| Commits / PR | branch `docs/95-invitation-leftovers` |
