### 2026-12-22 · P-F01.2 slice 2: password recovery (W2, #83)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #83 |
| Work completed | Four recovery methods on `AuthRepository` (K1, additive): `requestPasswordReset` (neutral for unknown addresses, mailer refusals and the per-address email limit), `openRecoveryLink`, `completePasswordReset`, `cancelPasswordReset`; the adapter keeps the recovery session out of the signed-in state (no saved record, a restart ends it, a restore does not end it while the form is open, a link never replaces a running session or an open recovery session, every exit drops it); `mapRecoveryError` and the two client codes `auth-recovery-link-expired` and `auth-rate-limited`; S-01 sub-states (request, neutral confirmation, new-password form, link error) run by `PasswordRecoveryController`; the custom-scheme deep link `il.ac.kinneret.porta://recovery-callback/` with the Android intent filter and `app_links`; the SDK's own deep-link handling is off. CONTRACTS §8.4 |
| Decisions | none (D-81 applies: recovery is demonstrated on the local stack with the mail inbox, on hosted only for organisation-member addresses) |
| Problems encountered | The SDK reports an expired link with the error code in `statusCode` and the error in `code`, so the link step treats every Auth answer as the link error. A restore running at cold start could revoke the recovery session of a link that arrived meanwhile; `_revoke` skips the revocation when a recovery session is held. The security review (PR149-01) found that GoTrue's per-address email limit exists only for real accounts, so the request step now treats it like an unknown address |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop (901 passed, 21 skipped); local full stack with the mail inbox, `supabase_recovery_test.dart` 6/6 and `supabase_auth_test.dart` 9/9 passed; device run not done (a device check for Lior, #156); see the PR for CI |
| Commits / PR | branch `feature/83-password-recovery` (PR #149, "Closes #83") |
