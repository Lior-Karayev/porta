### 2026-12-23 · Fix #210: sign-up answered without a session

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #210 |
| Work completed | A sign-up that the server accepts but answers without a session ("Confirm email" on) is now the outcome `SignUpPendingConfirmation` (`auth-signup-confirmation-pending`) instead of `AuthUnavailableFailure`. S-01 sign-up shows "Check your email to confirm your address, then sign in." (en and he) with a Sign in button. It is shown for a new or a not yet confirmed address; an existing confirmed address keeps the AC-14.3 message. P-F01.2 §14 notes that the app degrades safely when confirmation is on; CONTRACTS §7.1 and `error_codes.json` register the new client code |
| Decisions | none. Rate limits keep their documented mapping (CONTRACTS §8.2 and §8.4, confirmed by Lior on 22 Dec 2026): sign-in and sign-up map them to `AuthUnavailableFailure` |
| Problems encountered | The fake Auth port threw `user_already_exists` for a repeat sign-up with confirmation on; with confirmation on the real port answers a new or unconfirmed address with no session and a confirmed one with `user_already_exists`; the fake now mirrors that |
| Tests performed | `dart format`, `flutter analyze` (no issues), full `flutter test` (1310 passed, 25 skipped); new repository, registry and widget tests |
| Commits / PR | branch `fix/210-signup-no-session` |
