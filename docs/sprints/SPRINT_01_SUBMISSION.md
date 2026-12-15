# Sprint 01 — Submission checklist

**For:** Lior (Contributor C). **Deadline:** Tue 15 Dec 2026 23:59 Asia/Jerusalem (internal target 20:00). **Verified build:** code at `90d42d6` (14 Dec 2026); `main` is now `5dd771d`, code-identical (see the conditions in §1). Evidence: test report **T1** in `docs/testing/TEST_REPORTS.md`; sprint report `docs/sprints/sprint-01.md`; carryover `docs/sprints/SPRINT_CARRYOVER.md`.

## 1. Readiness verdict

**Declared: ready to submit within the reduced scope** (shared infrastructure, Home and navigation, P-F01, P-F06 on the local engine).

Basis: on `main` at `90d42d6`, format is clean, analyze reports 0 issues, 309 / 309 tests pass, the web build and Android debug build pass, P-F01 passes 21 / 21 criteria, P-F06 passes 28 criteria with 3 deferred and 0 failed, and the app was launched in Chrome (English and Hebrew) with Google static hosts blocked and made no network request. There is **no unresolved critical or release-blocking defect** known to QA.

Not gating, but you should know (details in §6): the product has two features, not three; F06 is an offline parser and not AI; the app was not run on a physical Android device or emulator.

**Conditions for this verdict (update, 14 Dec 2026):** the original condition ("nothing else is merged into `main` before submission, or QA re-runs T1") was triggered twice, by PR #4 (`ff9e5be`, 12:13:29Z) and by the QA docs PR #14 (`5dd771d`, 12:18:59Z). `main` is now `5dd771d` and is **code-identical** to the verified `90d42d6`: `git diff --name-only 90d42d6 5dd771d` lists only files under `docs/`, the root documents `AGENTS.md`, `CLAUDE.md` and `README.md`, and `.github/CODEOWNERS`. No file under `lib/`, `test/`, `assets/`, `web/` or `.github/workflows/` changed. T1 was therefore not re-run. The CTO independently re-ran the full verification on `ff9e5be` (clean clone: format, analyze, 309 / 309 tests, web and Android debug builds, demo script steps 1–9 in en-US and he-IL, secret scan), see the CTO review comment on PR #14 (task LIO-58): https://github.com/Lior-Karayev/porta/pull/14#issuecomment-7698924078. Any further code change on `main` before submission needs a new T1 run.

## 2. Pull requests and merge order

All code PRs and both documentation PRs below are merged. Merge authority is set by `AGENTS.md` §4 (D-42, in force since PR #4 was merged): the designated merge agent may merge **Low** and **Medium** PRs, and **Lior merges High** PRs. Before PR #4 was merged, the earlier rule D-26 applied (only Lior merged), so **no D-42 tier applied to PRs #1–#13**.

The order below is the actual GitHub merge order, read from GitHub on 14 Dec 2026 (merge times in UTC).

| Order | PR | Content | Tier as proposed by QA at the time (D-26 era) | Status |
|---|---|---|---|---|
| 1 | #1 | CP0 PRD v1.0 | Low (docs) | merged (21 Nov) |
| 2 | #2 | PRD v2.0, agent policy, sprint plan | Low (docs) | merged (13 Dec 22:22) |
| 3 | #3 | CP1 transition, feature-based ownership, Feature PRD template | Low (docs) | merged (14 Dec 05:12) |
| 4 | #5 | Feature PRDs P-F01, P-F06 | Low (docs) | merged (06:00) |
| 5 | #6 | CI (format, analyze, test, Android debug build) | Medium | merged (06:36) |
| 6 | #8 | Architecture and integration guide | Low (docs) | merged (07:27) |
| 7 | #7 | App skeleton, Home, navigation | Medium | merged (07:30) |
| 8 | #9 | P-F01 auth MVP | **High** (authentication) | merged (10:59:20) |
| 9 | #12 | PRD follow-up (QA M-1..M-6, D-44..D-50, D-55) | Low (docs) | merged (10:59:28) |
| 10 | #10 | P-F06 local drafts | Medium | merged (11:05) |
| 11 | #11 | P-F06 adapter seam | Medium | merged (11:06) |
| 12 | #13 | Offline web demo, editor wording | Low | merged (11:40) |
| 13 | **#4** | Merge policy D-42, D-43 (`AGENTS.md` §4) | Low (docs, policy) | **merged** (12:13:29, `ff9e5be`) |
| 14 | **#14** | QA docs PR: T1, sprint report, carryover, this checklist, work log, screenshots | Low (docs only) | **merged** (12:18:59, `5dd771d`) |

Notes:

- PRs #1–#13 were merged before PR #4, under D-26 (only Lior merged), so **no D-42 tier applied to them**. The tier column is the QA Lead's proposal at the time. It is kept for the record and is **not** a D-42 risk declaration.
- Under the `AGENTS.md` §4.2 table now in force, four of those labels would be wrong: **#4 is High** (governance files), **#6 is High** (every CI change is High), **#12 is High** (decision status changes), and **#14 is High** (academic submission artefacts), not Low or Medium. The other PRs were not re-assessed against §4.2.
- PR #14 was merged while the CTO review (LIO-58) was in progress. The merging account cannot be told apart from an agent's, because all agents use one GitHub account. Under §4.2 PR #14 is High, so only Lior may merge it; whether Lior did is for the CEO to confirm. See the CTO review comment on PR #14.
- This correction is itself a High PR (academic submission artefacts); Lior merges it after the CTO review.

## 3. Pre-submission checklist

- [x] PR #4 (merge policy) is merged (`ff9e5be`, 14 Dec 12:13Z).
- [x] The QA docs PR #14 is merged (`5dd771d`, 14 Dec 12:18Z).
- [ ] Merge the follow-up docs PR that corrected this package (LIO-60; High, so Lior merges it after the CTO review). Until it is merged, `main` still carries the stale statements.
- [ ] From a clean clone of `main` (`5dd771d` or later; code-identical to `90d42d6`): `flutter pub get`, `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test` (expect 309 passing).
- [ ] Build and launch the demo (§4). Check Demo Mode appears on the sign-in and home screens.
- [ ] Run the demo script (§5) once in Hebrew and once in English. The app follows the browser language. To switch: set Chrome's preferred language (Settings → Languages, move Hebrew or English to the top) or start Chrome with `--lang=he` or `--lang=en-US`, then reload.
- [ ] Check that the README and these notes say what you will say in the presentation (§6).
- [ ] Submit by 20:00 (internal) and no later than 23:59.

## 4. How to run the demo

Flutter 3.50.3 stable is required (`flutter --version`).

```bash
flutter pub get
# Web demo, works without internet:
flutter build web --no-web-resources-cdn --dart-define=PORTA_DEMO=true
cd build/web && python3 -m http.server 8080 --bind 127.0.0.1     # open http://127.0.0.1:8080/
# or, in development:
flutter run -d chrome
```

- **Does the web demo need internet?** **No**, if built with `--no-web-resources-cdn` as above. The fonts are bundled, and the app made no request to any non-local host in QA's run with the Google static hosts blocked. The default `flutter build web` (without the flag) loads CanvasKit and fonts from Google hosts and shows a blank page without internet.
- `--dart-define=PORTA_DEMO=true` is required for a **release** build. Without it the release build refuses to start (blank page), by design (AC-14.17).
- The Android debug APK builds with `flutter build apk --debug` (QA built it; it was **not** installed or launched on a device).
- Demo accounts: `resident@porta.local` (resident) and `admin@porta.local` (administrator), password `porta-demo`. Anyone can sign up; a new user is a resident of the demo community (D-49). Data stays on the device or browser profile.

## 5. Demo script (about 5 minutes)

1. Open the app. Say: the screen is in Hebrew and right to left, and shows **Demo Mode** (accounts are local, not security).
2. Sign in with a wrong password: the message "Email or password is incorrect" appears. Then sign in as `resident@porta.local` / `porta-demo`. Home "My permissions" opens.
3. Tap **Describe in words** and type `Plumber tomorrow 10:00-12:00 at Main gate, 3 times` (or in Hebrew `אינסטלטור מחר 10:00-12:00 בשער Main gate, 3 פעמים`). Tap **Create draft**.
4. Point out the editor: guest, type, gate, start, end, openings, each marked ✦ ("the parser filled this"), and the banner "Drafted by the basic offline parser. Please check every field." Say plainly that this is **not AI**; the Gemini engine is the next step.
5. Change a field (for example openings to 2) and tap **Save draft**. The list shows the draft with its source label.
6. Reload the page: you are still signed in and the draft is still there.
7. Open Settings or the sign-out icon, **Sign out**: the sign-in screen returns, and Back does not return to a private screen.
8. Optional: sign in as `admin@porta.local` and open `#/admin` ("Community admin" placeholder). As a resident the same address returns to Home.
9. Optional: sign up a new user; they land on Home.
10. Say what is not built: see §6.

If a step fails live, the fallback is the screenshots in `docs/testing/screenshots/t1-web-offline-*.png`.

## 6. Known limitations (say them before you are asked)

1. **Two features, not three.** The course asks for three per student. The scope is P-F01 and P-F06, by Lior's decision. Re-evaluation is open (Q-19, R-18).
2. **F06 is a basic offline parser, not AI.** No Gemini or Firebase call exists. The screens never claim AI. AC-13.7 (draft → permission, needs P-F02), AC-13.29 and AC-13.31 are **deferred, not failed**. Real-call checks were **not run**.
3. **Demo backend.** Sign-in is a local, on-device demo and is not security. There is no deployed backend. Permissions, invitations, guest page, gate simulator, activity and notifications (P-F02–P-F05) are not built.
4. **Verification gaps.** No physical device or emulator run, no iOS, no usability test, no performance measurements. The live web run was a scripted smoke test (Chrome, headless, 390×844), and the other criteria rely on the automated tests.
5. **CI.** CI runs on pull requests and `s01/**` pushes. There is no CI run on `main` itself. The last CI run on the PR #13 head is green (run 49274527088).
6. **Merge policy is in force.** PR #4 (D-42, D-43) was merged on 14 Dec 2026 (`ff9e5be`). From then on the designated merge agent merges Low and Medium PRs and Lior merges High PRs (`AGENTS.md` §4). PRs #1–#13 were merged under D-26.
7. **Browser language.** The app follows the device or browser language and defaults to Hebrew. The default web build needs internet (see §4).

## 7. Deliverables checklist (goal "Porta — Sprint 01 Academic Submission")

| # | Deliverable | Evidence | Verdict |
|---|---|---|---|
| 1 | 15-section PRDs for P-F01 and P-F06 | `docs/features/`, PR #5, #12 | done (merged) |
| 2 | Shared Flutter app infrastructure | PR #7, T1 | done (merged), verified on `main` |
| 3 | Home screen and navigation | PR #7, T1 live launch | done (merged), verified on `main` |
| 4 | Provider-independent backend architecture | `docs/architecture/BACKEND_ARCHITECTURE.md`, PR #8 | done (merged). Documentation and contracts; no deployed backend |
| 5 | Auth MVP | PR #9, T1 (21 / 21) | done (merged), demo backend |
| 6 | AI-assisted permission creation MVP | PR #10, #11, #13, T1 (28 pass, 3 deferred) | done for the local engine. The AI engine is **not** done (carryover CO-01-3) |
| 7 | Integration readiness for external contributors | `docs/team/INTEGRATION_GUIDE.md`, PR #8; `adapter_swap_test.dart` | done (merged) |
| 8 | CI | PR #6; runs 49274527088 and earlier | done (merged); no CI on `main` pushes |
| 9 | Test report, sprint report, carryover, work log | T1, `sprint-01.md`, `SPRINT_CARRYOVER.md`, `contributor-c.md` | done and merged in the QA docs PR #14 (`5dd771d`) |
