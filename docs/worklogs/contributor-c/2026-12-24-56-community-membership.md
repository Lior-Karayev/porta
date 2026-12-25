### 2026-12-24 · P-F01.3 community membership, server side (#56)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-supabase-engineer` (Orca bot, Claude Code) · reviewing: `porta-project-director` and its independent reviewers |
| GitHub Issue | #56 (server part; the app part is separate) |
| Work completed | `join_community`, `cancel_join`, `list_pending_members`, `decide_member`, the membership transition trigger and the pointer rule, also in `make_administrator` and `reinstate_member`; pgTAP, the login-path and two-session script, contract rows, error registry, demo seed |
| Decisions | none new (SB-23 option B and CONTRACTS section 14 as agreed) |
| Problems encountered | The migration's first timestamp sorted before week 2 and week 3 migrations, so a release for those weeks would have had to carry it. Renamed to `20270111090000` before the merge (D-86). CI does not run the login-path script yet (#249) |
| Tests performed | Local run before the rename: `supabase test db`, the concurrency, seed and setup scripts, `supabase db lint` (results in the PR). After the rename: CI at the PR head |
| Commits / PR | Branch `feature/56-community-membership`, PR #231 |
