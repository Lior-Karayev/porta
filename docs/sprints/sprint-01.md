# Sprint 01 — 13 to 15 Dec 2026 (academic submission increment)

**Status of this report:** written on 14 Dec 2026 after the final verification on `main` at `90d42d6` (test report T1 in `docs/testing/TEST_REPORTS.md`). Written by the QA Lead agent for Contributor C (Lior). Facts about PR content come from the merged PRs and the code on `main`. Nothing here marks unfinished work as done.

> **Naming.** `SPRINT_PLAN.md` §4 describes a "Sprint 1" (29 Nov – 12 Dec, M1, a deployed vertical slice P-F01–P-F05). The work reported here is the **Sprint 01 academic submission** of the Paperclip goal, a reduced scope set by Lior on 14 Dec 2026 (D-44–D-50, `SPRINT_PLAN.md` §10 Revision 1). The original M1 slice is **not** delivered. It is logged in `SPRINT_CARRYOVER.md` (CO-01-1).

## 1. Sprint goal
Deliver, by Tue 15 Dec 2026 23:59 (internal target 20:00, Asia/Jerusalem), the shared Flutter app infrastructure, Home and navigation, **P-F01** (sign-up, sign-in, sign-out, persistent sign-in; local demo backend) and **P-F06** (describe a permission in words → local rule-based draft → create, edit, save drafts, with no dependency on P-F02), with Feature PRDs, a provider-independent backend architecture, CI, and a QA package.

## 2. Committed work

| Item | Feature | Task | Contributor | AI support |
|---|---|---|---|---|
| PRDs | P-F01, P-F06 | Feature PRDs, 15 sections (LIO-5), requirements review (LIO-10/20) | C | Paperclip agents (PM, QA review) |
| Skeleton | Shared | Flutter app infrastructure, Home, navigation (LIO-7) | C | Paperclip Frontend agent |
| Architecture | Shared | Provider-independent backend architecture, integration guide (LIO-6) | C | Paperclip Backend agent |
| Auth | P-F01 | Auth MVP (LIO-8) | C | Paperclip Backend agent |
| Draft | P-F06 | AI-assisted permission creation MVP, local engine, adapter seam (LIO-9, LIO-19) | C | Paperclip Frontend and Backend agents |
| CI | Shared | Flutter CI (LIO-4, LIO-25) | C | Paperclip agent |
| QA | All | Reviews, final verification, test report, submission package (LIO-12) | C | Paperclip QA Lead |

## 3. Milestone and deadlines in this sprint
Course submission **Tue 15 Dec 2026** (internal target 20:00). It is a CP1 increment toward M2 (30 Jan 2027, proposed), not the M1 deliverable.

## 4. Outcome

| Item | Status at sprint end | PR | Notes |
|---|---|---|---|
| Feature PRDs P-F01, P-F06 | `DONE` (merged) | #5, #12 | revision 2.2 |
| Skeleton, Home, navigation | `DONE` (merged) | #7 | |
| Backend architecture and integration guide | `DONE` (merged) | #8 | documentation and contracts only, no deployed backend |
| Auth MVP, local demo backend | `DONE` (merged) | #9 | demo only, not security. A real backend is carryover |
| F06 local draft MVP | `DONE` (merged) | #10 | local rule-based engine, not AI |
| F06 remote-engine adapter seam | `DONE` (merged) | #11 | seam, fakes and JSON reader only. No real engine, no network code |
| Offline web demo and editor wording | `DONE` (merged) | #13 | |
| CI | `DONE` (merged) | #6 | CI runs on PRs and `s01/**` pushes, not on pushes to `main` |
| Merge policy (D-42, D-43) | `MERGED` | #4 | merged 14 Dec 2026 12:13Z (`ff9e5be`), after this report was first written. Docs only, did not gate the submission |
| QA package (this report, T1, submission checklist, carryover, work log) | `MERGED` | #14 | merged 14 Dec 2026 12:18Z (`5dd771d`). Docs only; stale statements corrected in a follow-up docs PR (LIO-60) |
| Gemini / Firebase real engine, F06 → F02 conversion, real backend, P-F02–P-F05 | `NOT_STARTED` | — | `SPRINT_CARRYOVER.md` |

## 5. Acceptance and integration tests
Full record in **T1** (`docs/testing/TEST_REPORTS.md`): format clean, analyze 0 issues, 309 / 309 tests pass, web and Android debug builds pass, P-F01 21 / 21 acceptance criteria pass, P-F06 28 pass and 3 deferred (AC-13.7, AC-13.29, AC-13.31) and 0 fail. The app was launched in Chrome with all Google static hosts blocked and made no network request. **Not run:** real Gemini or Firebase, a physical device or emulator, iOS, usability test, performance measurements.

## 6. Code walkthrough
Grounded in the code on `main` at `90d42d6`.

- **Important changes:** a composition root that picks the local backend only in debug, profile or an explicit demo build; local sign-in with a persisted session; a rule-based draft engine behind an interface; a local draft store; an adapter seam so a remote engine can be added without touching a screen.
- **Main classes and functions:**
  - `lib/app/dependencies.dart` — `AppDependencies` — builds every repository and service once; the only place that names a concrete implementation.
  - `lib/app/router.dart` — `redirectForSession()` — decides where a user may go (signed out → sign-in, resident refused on `/admin`).
  - `lib/core/config/build_flavor.dart` — `BuildFlavor` — refuses to start a release build that lacks `PORTA_DEMO=true` (AC-14.17).
  - `lib/features/auth/domain/auth_repository.dart` — `AuthRepository` — provider-independent interface.
  - `lib/features/auth/data/local/local_auth_repository.dart` — `LocalAuthRepository` — demo-only sign-up, sign-in, session restore, 30-day rule.
  - `lib/features/auth/data/local/password_hasher.dart` — `PasswordHasher`, `SaltedHash` — salted hash, no plaintext password.
  - `lib/features/ai_draft/data/local/local_rule_based_draft_service.dart` — `LocalRuleBasedDraftService` — regular-expression parser for simple Hebrew and English sentences.
  - `lib/features/ai_draft/domain/draft_sanitizer.dart` — clears out-of-range values and gates of another community.
  - `lib/features/ai_draft/domain/fallback_draft_service.dart` — `FallbackDraftService` — tries a remote engine if one is configured, else uses the local engine; the seam for a future Gemini engine.
  - `lib/features/ai_draft/data/local/local_draft_repository.dart` — `LocalDraftRepository` — saves drafts per user.
- **Data flow (main scenario):** Describe screen → `DescribeController` → `AiDraftService` (the local engine) → `DraftSanitizer` → draft editor → "Save draft" → `LocalDraftRepository` (on-device storage, keyed by the user id) → drafts list.
- **Programming concepts introduced:** interface and dependency injection, fakes and a fake clock, result types, form validation, regular-expression parsing, data minimisation (entries already in `docs/learning/CODE_CONCEPTS.md`). This QA task adds none.
- **Important technical decisions:** D-45, D-46, D-48, D-49, D-51, D-52, D-53, D-55.
- **Five possible exam questions:**
  1. Why does `AppDependencies` choose the implementation, and what changes when a real backend replaces `LocalAuthRepository`? (`dependencies.dart`, `adapter_swap_test.dart`)
  2. Why is only the user id stored in the session, and how are role and status obtained after a restart? (`local_auth_repository.dart`, AC-14.14)
  3. How does the 30-day session rule work with an injected clock? (`auth_rules.dart`, AC-14.16)
  4. What does the sanitiser do with "1000 times" or a gate of another community? (`draft_sanitizer.dart`, AC-13.3, AC-13.10)
  5. Why does the demo make zero network calls, and what has to change to connect a remote engine? (`fallback_draft_service.dart`, `remote_draft_engine.dart`, AC-13.28)

## 7. Documentation updated
Feature PRDs (PR #5, #12), architecture and integration guide (PR #8), decision log, `TEST_REPORTS.md` (T1), this report, `SPRINT_CARRYOVER.md`, `SPRINT_01_SUBMISSION.md`, `docs/worklogs/contributor-c.md`. The Code Concepts Index was not changed in this task.

## 8. Risks and problems
- **R-18 / Q-19 (open):** the course asks for three features per student. The scope is two (P-F01, P-F06), by Lior's decision. Re-evaluation is after both work.
- **Demo is not security:** local accounts live on the device. A release build without `PORTA_DEMO=true` does not start.
- **F06 is not AI in this build:** it is a basic offline parser, and the screens say so. Gemini through Firebase AI Logic (D-55) is not connected.
- **No CI on `main` pushes:** the merge commit has no CI run of its own. Mitigated by the local run in T1 and the PR #13 run.
- **Process:** the merge stack was re-planned several times (stacked branches, then retargeting to `main`). Final readiness had to wait for the merges.

## 9. Retrospective
- **Went well:** acceptance criteria were written first and tagged in the tests, so the per-criterion check was mostly a lookup; the web demo's dependency on the internet was found in functional review and fixed in PR #13.
- **To change:** two criteria (AC-13.4, AC-13.5) and AC-14.21 are covered by tests that do not carry their ID; tag tests with every criterion they cover. Add CI on pushes to `main`.
- **Action for the next sprint:** run the app on a real Android device or emulator, and make the real-backend decision (Q-09).
