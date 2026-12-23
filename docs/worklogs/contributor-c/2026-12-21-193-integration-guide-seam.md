### 2026-12-21 · Integration guide §4.1a: the seam and the wired gate list (#193)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director`; reserved (`docs/team`), merged by Lior |
| GitHub Issue | #193 (the guide text of PR #192 is now out of date) |
| Work completed | `docs/team/INTEGRATION_GUIDE.md` §4.1a says three things that changed with #197: the gate list is wired (`SupabaseGateRepository`, `activeGateNames` filled, `UnavailableGateRepository` removed); an owner wires an adapter by adding one line in `buildSupabaseFeatures` (`lib/app/supabase_features.dart`) with a test in `test/app/dependencies_test.dart`, not by editing `_createSupabase`; the "Known gap" paragraph became "The seam (#193)". The `hooks` object is not in the context yet, and the guide says so |
| Decisions | none |
| Problems encountered | none |
| Tests performed | Documentation only: every name in the text checked against `develop` (`rg`); no build |
| Commits / PR | branch `docs/integration-guide-seam` (PR "Refs #193") |
