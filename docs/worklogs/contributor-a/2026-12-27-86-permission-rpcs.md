### 2026-12-27 · P-F02.2 permission functions on the server (#86)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026–2 Jan 2027) |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #86 |
| Work completed | `create_one_time_permission`, `list_my_permissions`, `get_permission` and their helpers; pgTAP `41_`, rows in `91_`, `97_` and `35_`; a script for simultaneous creates; the permission codes and enums in the registries; CONTRACTS sections 7, 15 and 16.4; FD-02.16 in the epic PRD |
| Decisions | Daniel confirmed on 26 Dec that the notification is the only field that changes after creation, so stored columns are compared and there is no payload hash (D-66). The gate row is read directly and not through `gate_state`, which is in a week-4 migration that this release leaves out. An end more than 1096 days away is refused |
| Problems encountered | The Supabase image and the Flutter SDK are not available in the agent's environment |
| Review | Two internal reviewers (D-85, Claude Code subagents: security, correctness) approved `6dbc13c` with no High finding. Fixed after it: untested view values, untested one-time-only guards, two tests that would fail on 17 Jan 2027, an unregistered error for extreme dates. Left open: no limit on the number of permissions of one resident |
| Tests performed | See the PR for counts and SHA. PostgreSQL 17.11 with pgTAP and stand-ins for the Supabase schemas, not the Supabase image. `supabase test db`, `dart format`, `flutter analyze` and `flutter test`: not run locally, left to CI |
| Commits / PR | Branch `feature/86-permission-rpcs` |
