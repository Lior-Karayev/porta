### 2026-12-21 · Backport of the session-refresh fixes (#167, #180) to release/v0.4.0, without password recovery

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · requested by `porta-project-director` (selective release v0.4.0 report, section 2.2) |
| GitHub Issue | #167 (RQA-B-01, B-03 to B-07, B-11); the source is #180, merged as 32ca9ae |
| Work completed | The #180 changes on top of `release/v0.4.0`, minus everything about password recovery (W3): a refresh that fails with a 4xx ends the session (the adapter no longer shows a signed-in user over an SDK with no session), nothing is published for a user the SDK no longer holds, `dispose` stops queued work, a stray sign-in that finishes after the adapter's timeout is ended (`_dropStraySession`, with no recovery condition), the pre-sign-out hook note, the `SUPABASE_URL` rule (no path, query or fragment) and its tests, and CONTRACTS §8.2 and §8.3. The recovery sentence of CONTRACTS §8.2 ("the three recovery steps ... §8.4") was left out because §8.4 does not exist on this branch |
| Decisions | none |
| Problems encountered | The cherry-pick conflicted where develop has recovery code (`_endRecovery`, `_recoveryFailure`, the `_recovery` flag); those were not taken. The test file of the recovery slice does not exist on the release branch and was not added; the two `_recoveryUser` lines of the fake port were dropped |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the branch; a search for recovery symbols, routes, deep links and strings found only unrelated words |
| Commits / PR | branch `backport/180-session-refresh` (no PR into `main`) |
