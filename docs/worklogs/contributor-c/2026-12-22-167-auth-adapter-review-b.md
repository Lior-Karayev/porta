### 2026-12-22 · Auth adapter fixes from the pre-release review B (#167)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · QA source: `porta-project-director` (review B of develop `21dee0f`) |
| GitHub Issue | #167 (RQA-B-01, B-03 to B-07, B-11) |
| Work completed | B-01 (Medium): a test first, with a fake port that models the real SDK (a refresh that fails with a 4xx removes the SDK session and reports `signedOut` before the error); the adapter now treats "the SDK holds no session" as signed out at restore and at every revalidation instead of publishing a display copy over nothing. B-03: nothing is published, and no record rewritten, for a user the SDK no longer holds. B-04: the `_revoking` guard is proved by a test that holds the revocation open (removing the guard fails it). B-05: `dispose` stops queued work (no publish, no timer). B-06: a sign-in that finishes inside the SDK after the adapter's timeout is ended as a stray session. B-07: the hook DartDoc and CONTRACTS §8.3 say a hook uses the Supabase client's session only. B-11: the URL rule refuses a path other than `/`, a query and a fragment, with tests. CONTRACTS §8.2 and §8.3 updated |
| Decisions | none. Accepted, with the reason: the late sign-up of B-06 leaves an account and a retry says "email already used", which already tells the user to sign in; no extra message |
| Problems encountered | The new stray-session rule meant two repositories on one fake port took each other's sign-in for a stray one; two recovery tests that used two repositories now dispose the first, as the app has one |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; mutation checks: without the `_revoking` guard the B-04 test fails, without the `currentUser` check the B-01 tests fail; see the PR for CI |
| Commits / PR | branch `feature/167-auth-adapter-fixes` (PR "Closes #167") |
