### 2026-12-25 · Server text follow-ups after the role matrix and provider switch-off merges (#236, #70)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-supabase-engineer` (Orca bot, Claude Code) · reviewing: `porta-project-director` |
| GitHub Issue | #236 (F10, F11), #70 (follow-ups of the reviews of #238) |
| Work completed | Text only. CONTRACTS.md and the migrations README: the selective-release procedure for the week-4 migrations, the corrected `service_role` default-grant rule, the release order of `20270118090000`, and the provider switch-off under `AI_DISABLED` and section 15. Runbook: the meaning of `report_failed`. `error_codes.json`: the `AI_DISABLED` meaning. |
| Decisions | None. |
| Problems encountered | None. |
| Tests performed | Contract tests under `test/contracts/` run locally; see the PR for the result. No SQL changed, so no local database run; `Supabase pgTAP` runs in CI. |
| Commits / PR | Branch `feature/236-server-text-followups` |
