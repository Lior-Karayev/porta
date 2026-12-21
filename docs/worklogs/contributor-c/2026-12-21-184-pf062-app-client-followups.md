### 2026-12-21 · P-F06.2 app client: Low follow-ups of the #183 review (#184)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #184 (findings PR183-01 to PR183-04 of the review of #183) |
| Work completed | PR183-01: a test on the Supabase branch with a real client whose `functions` part is a spy and a real (offline) session: zero `ai-draft` calls before the notice is accepted, exactly one after, none for another user's acceptance and none after sign-out. PR183-02: the policy takes the user id from the same client session (`client.auth.currentSession`) that the function port uses, not from the session controller. PR183-03: the guardrail that only `_createSupabase` builds the remote engine now checks the body of that function (brace matching), with a test of the helper. PR183-04: when the notice choice cannot be read, the policy returns `notAcknowledged`, so no request is made and the banner is N-1, not the "AI is unavailable" text of N-2 |
| Decisions | none |
| Problems encountered | The SDK's local sign-out removes the session and then calls the server, which fails offline; the test expects that error and checks that the session is gone |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test --concurrency=2`: 1282 passed, 21 skipped (integration tests need the local stack) |
| Commits / PR | branch `feature/184-pf062-app-client-followups` (PR "Closes #184") |
