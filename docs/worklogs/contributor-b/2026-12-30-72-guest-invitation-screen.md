### 2026-12-30 · P-F03.3 slice 2: the in-app invitation screen (S-11)

| Field | Value |
|---|---|
| Sprint | Sprint 3 (27 Dec 2026 – 9 Jan 2027) |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #72 |
| Work completed | S-11 with every state of W-01, its controller, and the adapter of the Edge Function `invitation-status`. No route, no link receiver and no wiring: those are slice 1, which needs Lior's agreement first |
| Decisions | none. The adapter does not use the app's Supabase client, so the server is not told who a signed-in guest is |
| Problems encountered | none |
| Tests performed | Unit, loopback HTTP and widget tests, English and Hebrew, accessibility checks; a test compares every text with the page's `texts.js`. Unverified: a real link on a phone, the deployed function |
| Commits / PR | branch `feature/72-guest-invitation-screen` |
