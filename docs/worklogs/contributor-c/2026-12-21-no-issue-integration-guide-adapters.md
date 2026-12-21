### 2026-12-21 · INF: integration guide for feature adapters on Supabase (W1, TR-09)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-project-director (Claude Opus 5.5, Orca desktop) → implementing · reviewing: Lior (reserved content, AGENTS.md §4.4) |
| GitHub Issue | none; teammate readiness audit (`TEAMMATE-READINESS.md`, TR-09) |
| Work completed | `docs/team/INTEGRATION_GUIDE.md` §4.1a rewritten for the real state. `supabase_flutter`, `BackendKind.supabase`, the one client in `_createSupabase`, INF.1 and the P-F01.2 adapter already exist. It gives the steps for an owner's adapter: a port over the shared `client`, wiring in `_createSupabase`, and the fake-port, fake-SDK-part and `_CountingFactory` test patterns, with the real files. It names the shared files and the D-57/D-79 review path. A "Known gap" paragraph says there is no separate client seam for feature adapters. §4.1 step 4 no longer says the Supabase case is added later |
| Decisions | none new (the client seam is left to Lior) |
| Problems encountered | none |
| Tests performed | Documentation only: no code changed; CI at the PR head |
| Commits / PR | branch `docs/integration-guide-adapters` (PR to `develop`, reserved: Lior merges) |
