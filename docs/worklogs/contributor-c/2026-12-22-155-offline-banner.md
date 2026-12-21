### 2026-12-22 · NFR-14: app-wide offline banner (W2, #155)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #155 (found by the NFR verification plan, #148) |
| Work completed | `ConnectivityMonitor` (a small health request of the Supabase backend at start, every 30 s in the foreground and on resume; offline after two failed checks in a row; the time of the last success is kept), `OfflineBannerHost` in `MaterialApp.builder` (the banner above every route, the page below keeps all the rest), Hebrew and English strings "Offline: last updated hh:mm", the probe reuses the Auth health URL of the server-status tile; Demo Mode has no server and no banner |
| Decisions | none. No new package: `connectivity_plus` would only say whether the phone has an interface, not whether the Porta server answers |
| Problems encountered | A screen-reader test through the semantics tree could not find the banner node, so the test checks the live-region `Semantics` widget and its label instead |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; widget tests for going offline and back, never blocking, typed text kept, S-01, Hebrew RTL, 200% font, no banner in Demo Mode; see the PR for CI |
| Commits / PR | branch `feature/155-offline-banner` (PR "Closes #155") |
