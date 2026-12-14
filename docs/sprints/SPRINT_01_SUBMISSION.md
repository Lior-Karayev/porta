# Sprint 01 — Submission checklist

**For:** Lior (Contributor C). **Deadline:** Tue 15 Dec 2026 23:59 Asia/Jerusalem (internal target 20:00). **Verified build:** `main` at `90d42d6` (14 Dec 2026). Evidence: test report **T1** in `docs/testing/TEST_REPORTS.md`; sprint report `docs/sprints/sprint-01.md`; carryover `docs/sprints/SPRINT_CARRYOVER.md`.

## 1. Readiness verdict

**Declared: ready to submit within the reduced scope** (shared infrastructure, Home and navigation, P-F01, P-F06 on the local engine).

Basis: on `main` at `90d42d6`, format is clean, analyze reports 0 issues, 309 / 309 tests pass, the web build and Android debug build pass, P-F01 passes 21 / 21 criteria, P-F06 passes 28 criteria with 3 deferred and 0 failed, and the app was launched in Chrome (English and Hebrew) with Google static hosts blocked and made no network request. There is **no unresolved critical or release-blocking defect** known to QA.

Not gating, but you should know (details in §6): the product has two features, not three; F06 is an offline parser and not AI; the app was not run on a physical Android device or emulator; PR #4 is still open.

**Conditions for this verdict to stay true:** nothing else is merged into `main` before submission, or QA re-runs T1 after it. The QA docs PR itself changes only documentation.

## 2. Pull requests and merge order

All code PRs are already merged. Only Lior merges (`AGENTS.md` §4).

| Order | PR | Content | Risk tier | Status | Merger |
|---|---|---|---|---|---|
| 1 | #6 | CI (format, analyze, test, Android debug build) | Medium | merged | (already merged) |
| 2 | #8 | Architecture and integration guide | Low (docs) | merged | (already merged) |
| 3 | #7 | App skeleton, Home, navigation | Medium | merged | (already merged) |
| 4 | #9 | P-F01 auth MVP | **High** (authentication) | merged | (already merged) |
| 5 | #12 | PRD follow-up (QA M-1..M-6, D-44..D-50, D-55) | Low (docs) | merged | (already merged) |
| 6 | #10 | P-F06 local drafts | Medium | merged | (already merged) |
| 7 | #11 | P-F06 adapter seam | Medium | merged | (already merged) |
| 8 | #13 | Offline web demo, editor wording | Low | merged | (already merged) |
| — | #5, #3, #2, #1 | Feature PRDs and earlier CP0/CP1 docs | Low (docs) | merged | (already merged) |
| **Open** | **#4** | Merge policy D-42, D-43 | Low (docs, policy) | open, CLEAN, **does not gate the submission** | Lior |
| **Open** | QA docs PR (`s01/qa-submission`) | T1, sprint report, carryover, this checklist, work log, screenshots | Low (docs only) | ready for human review | Lior |

The merge status of each PR was read from GitHub on 14 Dec 2026. The risk tiers are the QA Lead's proposal (High = authentication). Under `AGENTS.md` §4, only Lior merges the two open PRs.

## 3. Pre-submission checklist

- [ ] Decide on PR #4 (merge it, or leave it open).
- [ ] Merge the QA docs PR (docs only), or submit without it.
- [ ] From a clean clone of `main`: `flutter pub get`, `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test` (expect 309 passing).
- [ ] Build and launch the demo (§4). Check Demo Mode appears on the sign-in and home screens.
- [ ] Run the demo script (§5) once in Hebrew and once in English.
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
6. **PR #4 is open.** Merge policy (D-42, D-43) is not in force until Lior merges it.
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
| 9 | Test report, sprint report, carryover, work log | T1, `sprint-01.md`, `SPRINT_CARRYOVER.md`, `contributor-c.md` | done in the QA docs PR (not merged until Lior merges it) |
