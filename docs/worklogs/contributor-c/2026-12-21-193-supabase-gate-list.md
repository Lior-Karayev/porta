### 2026-12-21 · P-F01.4 slice: the server gate list and a seam for feature adapters (#193)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #193 (early slice of P-F01.4; closes TR-03 of the teammate readiness audit) |
| Work completed | `SupabaseGateRepository` over `list_active_gates()` through a small port (`GateListPort`, `SupabaseGateListPort`): no community id is ever sent (C5, D-67); the `communityId` argument is only compared with the session's community (a mismatch is logged without an id and answered with an empty list and no request); `permission-not-allowed` gives an empty list; any other failure is `gates-unavailable`. `ActiveGateNames` keeps the gate names for the synchronous draft context, so P-F06 drafts see the real gates (`activeGateNames`). The seam: `lib/app/supabase_features.dart` (`SupabaseFeatureContext`, `SupabaseFeatures`, `buildSupabaseFeatures`) is the one place where a feature owner wires their adapter from the one shared client; `_createSupabase` only calls it |
| Decisions | none (the seam is a documented convention, not a decision of the log) |
| Problems encountered | The draft context is synchronous, so the names are read in the background after sign-in and the first draft in a session may still see an empty list (the resident then picks the gate) |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test`; unit tests over a fake port, the cache and the Supabase build; one local-stack integration test as the four seeded users (skipped without `PORTA_IT_*`, not run here) |
| Commits / PR | branch `feature/193-supabase-gate-list` (PR "Closes #193") |
