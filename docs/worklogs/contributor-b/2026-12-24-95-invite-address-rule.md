### 2026-12-24 · P-F03.2: one text rule for the guest page address

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 (feature #62) |
| Work completed | Fix requests PR247-F2 to F5: `AppConfig.parseInviteBaseUrl` now has one allowlist for the whole text, and a production build refuses the reserved names (`.example`, `.test`, `.invalid`). README, `SERVER_SECRETS.md`, CONTRACTS and the PRD say the same. New widget test: Share, Copy and the QR code carry the same server link (AC-05.20) |
| Decisions | none new. Lior approved the PRD edit of PR #247 on 24 Dec 2026 (hosted O-8 before the release to `main`, R-F032-4) |
| Problems encountered | Two earlier rules listed the forbidden characters and each missed some. The new rule lists the allowed ones |
| Tests performed | `dart format`, `flutter analyze`, `flutter test` |
| Commits / PR | branch `fix/95-invite-address-rule` |
