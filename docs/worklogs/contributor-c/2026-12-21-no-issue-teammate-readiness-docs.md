### 2026-12-21 · INF: contributor readiness documentation fixes (W1, TR-01, TR-12, TR-13)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-project-director (Claude Opus 5.5, Orca desktop) → implementing · reviewing: post-merge QA (AGENTS.md §4.3) |
| GitHub Issue | none; teammate readiness audit (`TEAMMATE-READINESS.md`, TR-01, TR-12, TR-13) |
| Work completed | TR-01: `supabase/README.md` states the D-57 rule (Lior's agents never write P-F02–P-F05 migrations; each owner's own agent may), points to the shared baseline migration, replaces the D-42 merge line with D-79 and the migration scan of AGENTS.md §4.3, records that pgTAP runs in the required `Supabase pgTAP` check and that CI pins CLI 3.6.0, and drops "once #122 is merged". TR-12: `README.md` describes the INF.1 client and the P-F01.2 auth adapter on `develop`, `config/local.example.json` and the D-60/D-69 build-time names. TR-13: a Windows block in `supabase/README.md` (Docker Desktop with WSL 2, CLI 3.6.0 through `npx`, `start`/`db start`/`test db`, a PowerShell seed re-run with `docker cp` and `psql -f`) |
| Decisions | none new |
| Problems encountered | Docker was not running on the desktop, so the Windows commands were checked against `flutter-ci.yml` and `config.toml`, not run |
| Tests performed | Documentation only: no code, test or migration changed; CI at the PR head |
| Commits / PR | branch `docs/teammate-readiness` (PR to `develop`) |
