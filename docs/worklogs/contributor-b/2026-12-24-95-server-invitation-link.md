### 2026-12-24 · P-F03.2: the app reads the real invitation link from the server

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 (feature #62) |
| Work completed | `SupabaseInvitationRepository` over the port `InvitationLinkPort` (`link_for()`), wired together with the share sheet in `buildSupabaseFeatures`; `AppConfig.parseInviteBaseUrl` reads `PORTA_INVITE_BASE_URL` (C13). The review findings PR218-01 to PR218-09 are applied in the text of the P-F03.2 PRD |
| Decisions | none new. A missing or invalid address does not stop the app: only S-05 shows its error state (AC-05.21) |
| Problems encountered | The server functions (#94) and P-F02's table and adapter (#85 to #87) are not on `develop` yet, so S-05 cannot be opened in a Supabase build and no end-to-end check was possible |
| Tests performed | `dart format`, `flutter analyze` (no issues), `flutter test`. New: the address rule, the adapter and its port (both refusals, offline, timeout, unknown error, wrong answers), and the wiring against a small HTTP server on the same machine. AC-05.14 (two devices) is **not verified** yet |
| Commits / PR | branch `feature/95-server-invitation-link` |
