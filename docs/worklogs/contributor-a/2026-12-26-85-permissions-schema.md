### 2026-12-26 · P-F02 permission tables (#85)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #85 |
| Work completed | Tables `permissions` (E-04) and `recurrence_rules` (E-06) with their checks, keys and indexes; RLS on, no privilege for any API role; pgTAP `35_`; CONTRACTS section 16 |
| Decisions | For Daniel to confirm (D-66): `notify_on_entry` is the only field that can change after creation, so its created value is kept in `created_notify_on_entry` and there is no payload hash; `on delete restrict` on the three parent keys |
| Problems encountered | The invitation row in the same transaction (C11) needs the create RPC, so it comes with #86 after #94. The enum fixture cannot hold `ONE_TIME` → `oneTime` under the present lower-case rule (open point for Lior, CONTRACTS section 16.3) |
| Review | Two internal reviewers (D-85, Claude Code subagents: security, correctness) approved `b5da20e` with no High finding; their Medium finding about the default of `created_notify_on_entry` and most Low findings are fixed in the next commit |
| Tests performed | PostgreSQL 17.11 with pgTAP and stand-ins for the Supabase schemas, not the Supabase image: `35_` 81 of 81; the other files pass, except `96_`, which fails the same way without this change because of the stand-ins. The #94 migration and its 49 tests pass on these tables once its helper `add_permission` fills the new columns. `supabase test db` and the Flutter tests: not run locally, left to CI |
| Commits / PR | Branch `feature/85-permissions-schema` |
