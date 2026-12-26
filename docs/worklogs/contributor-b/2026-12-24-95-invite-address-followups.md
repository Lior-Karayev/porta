### 2026-12-24 · P-F03.2: fixes from the reviews of PR #240

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 (feature #62) |
| Work completed | `AppConfig.parseInviteBaseUrl` checks the text itself, not only the parsed address (S2). README, `SERVER_SECRETS.md`, CONTRACTS §7.1 and C12, and the P-F03.2 PRD corrected (S1, S4, S5, C-01, C-03, C-04). Tests: the QR code holds exactly the link, and S-05 over the server repository without an address (C-05) |
| Decisions | none new. The risk of a copied link staying in the clipboard is accepted and recorded in the PRD, R-F032-4 (S3). The PRD now asks for the hosted O-8 result before the release to `main`, as #94 does (PR218-03) |
| Problems encountered | `Uri.host` is already decoded, so a `%` in the host has to be looked for in the text |
| Tests performed | `dart format`, `flutter analyze` (no issues). `flutter test`: 3 of the new tests failed in the full run (one real gap in the `%` rule, one wrong widget key in the test); both files pass after the fix |
| Commits / PR | branch `fix/95-invite-address-followups` |
