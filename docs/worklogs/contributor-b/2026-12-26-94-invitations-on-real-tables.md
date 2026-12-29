### 2026-12-26 · P-F03.2: the invitations on the permission tables of #85

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #94 (feature #62) |
| Work completed | Merged `develop` with the tables of #85 (#263). The migration needed no SQL change. The test helper `add_permission` sets the new required columns. `link_for` has its row in the role matrix (`role_matrix.json`, `97_`) and its caller-state tests. CONTRACTS section 17 and the migrations README describe the new objects |
| Decisions | none new |
| Problems encountered | The allow-lists of `20_` and `22_`, which the branch had extended, were replaced on `develop` by the role matrix, so `develop`'s version of both files was kept |
| Tests performed | Local database: `supabase db reset`, all 17 pgTAP files pass. Six parallel sessions that create the same invitation: one row, one secret. `dart format`, `flutter analyze`, `flutter test` (1,602 passed, 31 skipped) |
| Not verified | Check O-8 on the hosted project (Lior, before the release to `main`); the app against a real server (after #86 and #87) |
| Commits / PR | branch `feature/94-invitation-rpcs` |
