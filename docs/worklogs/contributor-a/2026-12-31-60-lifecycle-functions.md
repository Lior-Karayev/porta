### 2026-12-31 · P-F02.3 suspend, resume and cancel on the server (#60, slice 1)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026–2 Jan 2027); the feature is due in W4 |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #60 |
| Work completed | `suspend_permission`, `resume_permission`, `cancel_permission` and two helpers; pgTAP `42_`; rows in `91_`, `97_` and the registries; the shared `transitions` cases, run by the local repository too; a two-session script; CONTRACTS sections 7.1, 15.1 and 16.5 |
| Decisions | None new. The three functions share one helper, so the order of role, lock, clock and decision exists once |
| Problems encountered | The Supabase image, Docker and the Flutter SDK are not available in the agent's environment. The permissions of the `97_` fixture had ended in the past, where a suspend is refused; they are now valid around the test's own time |
| Review | None yet. The session was started by a schedule, so the internal review of D-85 does not apply to it |
| Tests performed | See the PR for counts and SHA. PostgreSQL 16 with pgTAP and stand-ins for the Supabase schemas, not the Supabase image. `supabase test db`, `dart format`, `flutter analyze` and `flutter test`: not run locally, left to CI |
| Commits / PR | Branch `feature/60-lifecycle-rpcs` |
