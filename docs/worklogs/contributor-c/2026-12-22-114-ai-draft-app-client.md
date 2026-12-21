### 2026-12-22 · The app calls the ai-draft Edge Function (#114)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) |
| GitHub Issue | #114 (P-F06.2 slice: the app side of `ai-draft`, K14) |
| Work completed | `ProxyAiDraftService` (the remote engine behind the P-F06.1 seam): sends only `text` (redacted), `referenceInstant` in UTC and `timeZone`, with the signed-in session; maps every answer by the table of P-F06.2 §11 (the five registry codes, a gateway 401, a body that is not a draft or an error, no answer) to the local engine with banner N-2; the client **aborts the HTTP request at 8 s** (PR179-01) so the server stops a Gemini call nobody waits for. `SupabaseAiDraftFunctionPort` (the only code that touches `functions.invoke`), `AiDraftPolicy` (no signed-in user: `notConfigured`; notice not accepted: `notAcknowledged`; both N-1 and no request), `DataUseAcknowledgement` stored per user and notice version in `SharedPreferences`, the one-time notice sheet on S-13 (English and Hebrew, accepted by tap, dismissable, "Use basic draft" sends nothing). The remote engine is built only in the Supabase branch of `AppDependencies`; the local backend and the demo build still make no AI call (AC-13.28). Tests: adapter over a fake function including every case of the shared schema fixture, abort timing, policy and notice storage, S-13 widget flow in English and Hebrew with accessibility checks, composition root, a source guardrail |
| Decisions | none. Followed Q-F062-5 (notice once per user per device and notice version) and the PD's closing of F062-7 (no new build-time name) |
| Problems encountered | The fallback service and the adapter both time out at 8 s; only the adapter owns the abort, so the answer is the same whichever fires first. A banner mapping bug found while testing: `notAcknowledged` selected N-2; it now selects N-1 as AC-13.5 says |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; mutation checks: without the abort completion the abort test fails, without the acknowledgement check the policy and notice tests fail. No real call to Gemini or the hosted project (the real call is Lior's, AC-13.43) |
| Commits / PR | branch `feature/114-ai-draft-app-client` (PR "Closes #114") |
