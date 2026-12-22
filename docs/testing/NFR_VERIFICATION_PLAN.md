# Porta — NFR Verification Plan (issue #79)

**Status:** proposed plan, written by `porta-supabase-engineer` for Lior (INF, issue #79). **No measurement in this file has been taken.** Every number below is a threshold copied from the Master PRD (§7, NFR table), never a result. Dates are proposals for Lior to confirm; all of them are on or before **Fri 22 Jan 2027** (all Must scope integrated, delivery plan §4), with `v1.0.0` on Sun 24 Jan.

**Sources:** Master PRD NFR table (`docs/prd/src/07-group-C2.html`, rows NFR-01..NFR-22) and goals G2..G7 (`02-group-A2.html`); `docs/sprints/DELIVERY_PLAN_2027.md` §3, §4, §8; `docs/testing/USABILITY_TEST_PLAN.md`; `docs/testing/TEST_REPORTS.md` (where results are recorded); D-68, D-71 (SB-15, Q-11), D-77.

## 1. Rules for every verification

1. **A threshold is the PRD's, not ours.** A result that misses it is reported as a miss with the real number, a finding is filed, and Lior decides (fix, accept, or move). The plan never lowers a threshold.
2. **Evidence is a report entry** in `docs/testing/TEST_REPORTS.md` (template in §7) with the build (commit and app version), device, date, who measured, the raw values (all trials, not only the percentile) and the verdict. Raw files that are small and contain no personal data go in the same PR next to it. Nothing that was not run is written as passed; a check that could not run is "not run" with the reason.
3. **Which build.** The release candidate of the week (`v0.5.0` W3, `v0.6.0` W4, `v1.0.0-rc1` W5) on the hosted demo environment once it exists; before that, the local stack, marked as such. A final run of every measurement happens on `v1.0.0-rc1` (**Wed 20 – Thu 21 Jan**); earlier runs are rehearsals that find problems while there is time to fix them.
4. **Measurements need no new product code except where §6 says so.** Lior owns the measurements, the restore drill and the usability test; the engineer bots prepare scripts and harnesses. Feature owners own their screens' RTL and accessibility checks (§4.6, §4.8).
5. **No personal data** in any evidence: participants are P1, P2, ...; no account emails, tokens, IPs or phone numbers in logs attached to the report (NFR-05, NFR-09).

## 2. Measurement environment

| Item | Value |
|---|---|
| Phone | one mid-range Android phone, 2022 or later (NFR-01, NFR-03). Make and model are recorded in each report. Which phone exists is an open question to Lior (§8, Q-1) |
| Browser, network | Chrome on that phone, DevTools remote debugging with the **"Fast 4G"** throttling profile (NFR-01, NFR-02); the guest page is on Firebase Hosting (D-68), the Edge Functions and database on the hosted Supabase project (or the local stack for rehearsals, reported as such) |
| Cold and warm (SB-15, D-71) | NFR-01 is measured on **warm** calls; cold and warm Edge Function calls are measured and reported separately, never mixed in one percentile |
| Clock | the server clock decides everything (NFR-12); a measurement never relies on the device clock except where the metric is a local stopwatch |
| Data | the seeded demo environment (#76; fixed ids; CONTRACTS.md §5.8) restored to the seed state before each series (NFR-13) |

## 3. Overview: owner, date, evidence

"Measures" is who takes the measurement and signs the report. "Screens" are the feature owners who fix what the check finds. All dates are 2027. "Final" runs are on `v1.0.0-rc1`.

| NFR | What (PRD threshold) | Measures | Screens / code | Rehearsal | Final | Evidence (report id) | Needs |
|---|---|---|---|---|---|---|---|
| NFR-01 | gate opening: result on the guest page and OPEN on S-10, each ≤ 2 s at p95, 50 trials | Lior | Daniel (P-F04.3, P-F04.4) | Fri 15 Jan (harness on `v0.6.0`, local numbers) | Wed 20 Jan | T5-N01 | P-F04.3 integrated (internal target Tue 19 Jan), hosted project |
| NFR-02 | guest page status in ≤ 3 s, ≤ 1 MB compressed to the status render, all 10 cold loads | Lior | Daniel (P-F04.2) | Tue 12 Jan | Wed 20 Jan | T5-N02 | P-F04.2 (8 Jan) on Firebase Hosting |
| NFR-03 | app cold start to an interactive home screen ≤ 3 s, 10 launches | Lior | Feature Engineer (app startup path) | Fri 8 Jan (`v0.5.0`, with session restore) | Thu 21 Jan | T5-N03 | P-F01.2 (restore) on a real device; method from the FE (§4.3, §4.3a); a real phone, no emulator |
| NFR-10 | access events kept 12 months then deleted; account deletion by the setup script | Lior (script and test by the SE bot) | Avishag (P-F05.2 events), Daniel (receipts) | Fri 15 Jan (local) | Tue 19 Jan (hosted) | T5-N10 | proposed task N-2 (§6): retention purge and account-deletion script |
| NFR-13 | demo environment available for the full session; seed data restored in ≤ 15 min | Lior (drill); SE bot writes the procedure | — | local drill Sat 2 Jan; hosted drill Fri 15 Jan | Wed 20 Jan (before the usability sessions), Fri 22 Jan (before the demo) | T5-N13 | hosted project (#118, #120, #122 merged, deploy identity #104); demo-reset procedure (task N-1, §6) |
| NFR-15 | guest page WCAG 2.1 AA contrast and labels; app touch targets ≥ 48×48 dp; TalkBack labels; 200% font; status never by colour alone | each screen owner (checklist); Lior (TalkBack pass and guest-page audit) | Daniel (P-F02, P-F04), Avishag (P-F03, P-F05), Lior (P-F01, P-F06, shared) | owners' checklists Fri 15 Jan | Lior's pass Tue 19 – Wed 20 Jan; fixes by Thu 21 Jan | T5-N15 | all screens on `v0.6.0`; method from the FE (§4.6) |
| NFR-16 | recurring permission created and shared in a median ≤ 90 s (G3); guest opens in ≤ 2 taps (G4); every error says what happened and what to do | Lior (coordinator) | all (findings) | pilot with 1–2 people Sat 16 Jan | **sessions Wed 20 and Thu 21 Jan**, report Fri 22 Jan | T5-U (USABILITY_TEST_PLAN §6) | P-F04.3 for U2/U3; ≥ 5 participants recruited by Fri 8 Jan |
| NFR-17 | Hebrew UI, full RTL; dates in the community time zone, dd/MM, 24-hour | each screen owner; Lior (visual review) | Daniel, Avishag, Lior (own screens) | owners' sign-off Fri 15 Jan | Lior's review Tue 19 – Wed 20 Jan | T5-N17 | all screens on `v0.6.0`; method from the FE (§4.8) |
| NFR-04 | server-side authorisation; no direct client writes to counters, status fields, invitations or events | each feature owner (pgTAP of their tables); Lior (baseline) | Daniel, Avishag, Lior | **Fri 15 Jan** (Must by, with P-F01.4) | Wed 20 Jan (full `supabase test db` on `develop`) | pgTAP files + T5-N04 | P-F01.4; the allow-list tripwire of `20_baseline_privileges_test.sql` |
| NFR-09 | data minimisation: no guest phone number; the guest page never shows the resident's name, phone or address | each feature owner lists the personal data in their PRD; Lior checks | Daniel, Avishag, Lior | PRDs checked as they are approved | Tue 19 Jan (UI review of the guest page and S-06) | T5-N09 | every Feature PRD §"personal data" |

NFR-04 and NFR-09 are in the table because the delivery plan (§8) names them as Must without a single owning task; the others in §5 already have a task, and §5 lists what evidence each still owes.

## 4. How each NFR is verified

### 4.1 NFR-01 gate-opening latency (Lior)

**Setup:** phone and "Fast 4G" as in §2, warm guest page, an invitation of a seeded permission with enough remaining openings (a fresh invitation per 10 trials, so the counter never blocks a trial; limits NFR-06 apply, so space the trials over several minutes or use several invitations).
**Method:** 50 trials of "Open gate". (a) Time from the tap to the result shown on the guest page, read from the page's performance marks (`performance.mark` at the tap and when the result renders; the page is Daniel's, the marks are the contract: Q-2 in §8). (b) Time from the same tap to OPEN shown on the S-10 simulator, from a screen recording at 60 fps or a timestamp on the realtime event; Lior chooses one and writes it in the report.
**Evidence:** the 50 raw values for (a) and (b), p95 of each (the 48th value of the sorted 50, stated as such), warm and cold Edge Function calls reported separately (SB-15), device, build, hosted or local.
**Pass:** p95 ≤ 2 s for both. A fault-injection or double-tap trial is not a latency trial.

### 4.2 NFR-02 guest page cold load (Lior)

**Method:** 10 cold loads of the invitation link (DevTools: disable cache, clear storage between loads, "Fast 4G"). Time to the status render (the first paint that shows the community name and validity) and the **compressed bytes** transferred up to that moment, both from the DevTools Network panel exported as a HAR file (the HAR is stored without the token: the fragment `#...` is removed from the URL before it is attached).
**Pass:** **all 10** loads ≤ 3 s and ≤ 1 MB. One miss fails the NFR.
**Script (task N-3, #152):** `python scripts/har_to_nfr02.py load01.har ... load10.har [--csv nfr02.csv]` (Python 3.8 or newer, standard library only; one HAR per load, or one HAR with several page loads). Per load it prints the **status time** (start of the navigation to the end of the status request, the first request whose URL contains `/rest/v1/rpc/` or `/functions/v1/`; `--status-url TEXT` changes it) and the **compressed bytes on the wire up to that moment** (Chrome's `_transferSize`, else headers plus compressed body), then the verdict: **PASS** only with 10 loads, each ≤ 3000 ms and ≤ 1,000,000 bytes (a decimal megabyte, the stricter reading); a miss is FAIL, fewer than 10 loads is INCOMPLETE. The end of the status request is a lower bound of the render time (the paint follows it); when the page-side render mark of N-3 exists (Daniel), `--cutoff-ms LABEL=MS` counts to that mark instead, **one value per load** (the mark differs from load to load; repeat the option, or give `--cutoff-file FILE` with one `label,ms` row per load; a bare number fits a one-load run only, and a value that fits no load is an input error). The script prints no URL and warns when a HAR still holds a `#` fragment anywhere except in a response body: a request or redirect URL, any other link, and `pages[].title`, where Chrome writes the page URL; it names the place (for example `log.pages[0].title`), never the value. A time that is not a number is exit code 2. Tests: `python -I -m unittest discover -s scripts/tests`.
**Dependencies:** P-F04.2 on Firebase Hosting (D-68, Spark plan): the hosting URL, no custom domain.

### 4.3 NFR-03 app cold start (Lior; method from the Feature Engineer)

**Method (the FE's, 22 Dec 2026):** a **release** build (`flutter build apk --release`, installed on the phone; debug builds are not valid evidence). For each of **10 launches**: `adb shell am force-stop <applicationId>`, then `adb shell am start -W -n <applicationId>/.MainActivity`, and read `TotalTime`. Plus one **profile-mode** run with a `reportFullyDrawn()` call placed when S-02 shows its first list state, read from logcat (`Fully drawn`), to confirm that the counted moment is the interactive one.
**Counted moment:** the first frame of S-02 (signed-in user) or S-01 (signed out) after `main()` finished, so the time includes `AppDependencies.create` and `SessionController.restore()` (the app awaits the session restore before `runApp`).
**Cases:** (1) **online with a stored session**, the normal case and the judged one; (2) **offline with a stored session**, the worst case: the only blocking network call is the server check, capped at 3 s (`restoreTimeout`), so this case can approach the limit by itself and is reported next to (1); (3) first launch signed out, reported, not judged.
**Evidence:** all 10 values per case, the median and the maximum, the phone, the build commit, and whether all 10 meet ≤ 3 s. **Pass:** the PRD says "takes ≤ 3 s" for 10 timed launches: all 10 of case (1) must be ≤ 3 s; case (2) above 3 s is a **finding** for the Feature Engineer (shorten the cap or show the home screen before the check), not a silent pass.
**Script (#153, N-5):** `scripts/measure_cold_start.ps1`, Windows PowerShell 5.1 or later, with `adb` on the PATH (or `-AdbPath`). Prepare the case on the phone (release build installed, signed in or not, airplane mode on or off), then run `.\scripts\measure_cold_start.ps1 -Case online-signed-in` (also `offline-signed-in` and `first-launch`; `-Serial` when two devices are attached). For each of 10 runs it force-stops the app, starts `MainActivity` with `am start -W` and reads `TotalTime`; it writes one CSV per case (case, run, TotalTime and WaitTime in ms, launch state, device, version, git commit of the checkout it ran in, valid-evidence flag) and prints min, median, max and the verdict (**all 10 <= 3000 ms**) for the online case; the offline and first-launch cases are only reported. It **refuses a debuggable build or an emulator** unless `-AllowDebug` is given, and then marks every row "not valid evidence". It warns when a launch was not a `COLD` start. `-SelfTest` checks the parser and the summary without a device. The device must be a real mid-range phone: no emulator timing is valid (§4.3a).

#### 4.3a What the Feature Engineer reported (Orca, 22 Dec 2026)

- No physical phone is connected to the desktop and no one has recorded one; the emulator profiles on the desktop (Pixel 2, 3a, 4, Nexus 6, API 28–30) are not a mid-range 2022 phone. **NFR-03, the TalkBack pass and the visual RTL review are therefore device runs by Lior** (Q-1).
- No measurement script exists; the existing checks the plan can point at are `test/core/secret_scan_test.dart` (D-69 secret scan, relevant to NFR-08), the full `flutter test` in CI, and the local-stack integration tests (`test/integration/supabase_auth_test.dart`, skipped unless `PORTA_IT_SUPABASE_URL` and `PORTA_IT_PUBLISHABLE_KEY` are set).

### 4.4 NFR-10 retention and deletion (Lior; SE bot builds the script and the test)

**Two mechanisms, both server-side and both tested on the local stack and once on the hosted project:**
1. **Retention (12 months, D-71 Q-11):** a purge of access events (E-08 receipts and summaries) older than the retention period, run by the team's setup script (no scheduler on the Free plan is assumed). pgTAP: events older than 12 months are deleted, newer ones are kept, summaries follow the same rule, and nothing else is touched.
2. **Account deletion on request:** the setup script cancels the user's permissions (their links show the cancelled state), removes personal fields (profile name, device tokens, email in Auth), and replaces `guestNameSnapshot` in the user's events by "deleted"; events are otherwise kept for the retention period. pgTAP: each step, and a second run changes nothing.
**Evidence:** the pgTAP files, the script's dry-run output on seed data, and a short deletion report (before and after counts, no personal values).
**Pass:** the PRD's "deletion test": every step observable, including the cancelled link state seen on the guest page.
**Dependency:** both mechanisms are **new work with no task today** (N-2, §6). The retention period is 12 months (D-71); the PRD note "task for the CTO: check the deletion mechanism" is this item.

### 4.5 NFR-13 restore drill (Lior)

**Goal:** the demo environment is available for the whole demo and test session, and seed data is restored in **≤ 15 minutes**.
**Drill A (local, rehearsal):** `supabase db reset` on the local stack and the seed run (#76); stopwatch from the command to a signed-in demo resident seeing the demo community. A seed rerun without a reset must leave the data unchanged (pgTAP `30_`).
**Drill B (hosted, the real one):** the written **demo-reset procedure** (N-1): it returns the demo community, gates, accounts and memberships to the seed state and removes the data the test sessions created (permissions, invitations, events). It must not need the service-role key on any machine: it runs as a reviewed SQL file in the Supabase SQL editor by Lior, or through the `Supabase deploy` workflow; **a restore over hosted data is Lior's alone** (reserved). The encrypted pre-deploy backup of the deploy workflow (D-77) is the fallback for a damaged environment, and one decrypt-and-restore into a **scratch local database** is part of the drill (proves the backup is usable; it does not touch the hosted project).
**Evidence:** start and stop times of each drill, the number of steps, who ran them, and the check that the seeded sign-in and `get_my_session()` work afterwards.
**Pass:** ≤ 15 minutes from the decision to restore to a working demo, measured in drill B on the hosted project, repeated before the usability sessions (20 Jan) and before the demo (22 Jan). **Availability** ("for the full session"): the hosted project is not paused (Free plan pauses after inactivity: SB-03/D-71); Lior checks it is awake 30 minutes before each session and the report says so.

### 4.6 NFR-15 accessibility (screen owners; Lior's pass)

| Check | How | Who |
|---|---|---|
| Guest page contrast 4.5:1 for text and labels | an automated audit of the live page (axe or Lighthouse accessibility) plus a manual check of every state: ready, success, each denial reason, cancelled, invalid link; the audit output attached | Daniel fixes; Lior audits |
| App touch targets ≥ 48×48 dp | widget tests with Flutter's `androidTapTargetGuideline` for each screen, and a manual check of every tappable control | each screen owner for their screens |
| Screen-reader labels (TalkBack, Android) | a checklist per screen: every control announces a label; one pass with TalkBack on the phone | owners prepare; Lior's pass Tue 19 – Wed 20 Jan |
| 200% system font | each screen opened at font scale 2.0 (phone setting, or a widget test with `textScaler`), no clipped or overlapping text, all actions reachable | each screen owner |
| Status never by colour alone | per screen: every status shown also has text or an icon | each screen owner |

**State today (Feature Engineer, 22 Dec 2026):** one semantics and 48 dp test exists (`no_community_screen_test.dart`: size ≥ 48 and a label check) and two widgets use semantics; there are **no** `meetsGuideline` tests (`androidTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`) and **no** text-scale tests. The FE recommends both methods: an automated helper (`meetsGuideline` plus `MediaQuery(textScaler: TextScaler.linear(2.0))` with a no-overflow assertion) for S-01, S-02, S-03, S-04, S-05, S-06 and S-12, and one manual TalkBack pass per screen with a checklist (every control announced with a label, focus order, status never by colour alone). The helper is **task N-6** (§6), owner Feature Engineer, **not scheduled yet**; this plan asks for it by **Fri 8 Jan**, so each screen's test exists before the owners' checklists of Fri 15 Jan. The screens of the other owners get the same helper through the same file (the helper is shared; each owner adds their screens). **Update (#154, 21 Dec 2026):** the helper exists: `test/helpers/accessibility.dart` (`registerScreenAccessibilityTests`, `expectMeetsAccessibilityGuidelines`, `expectUsableAtLargeText`; its own tests are `test/helpers/accessibility_helper_test.dart`, which prove it fails when it should) and `test/accessibility/screens_accessibility_test.dart` applies it to S-01 (sign in and sign up), S-02, S-03, S-04, S-05, S-06 and S-12, in English and Hebrew: tap targets at least 48 dp, a label on every tappable control, and at 200% font no overflow with the primary actions reachable. An owner adds a screen with one call (the header of the helper shows how). `textContrastGuideline` is **on** for every screen since #172 (21 Dec 2026): the one failure it had reported (S-02 in Hebrew, 1.23:1) was **not a colour defect** but a mismatch of Flutter's guideline at the test default device pixel ratio of 3.0, which measured the pale green of the floating button instead of the heading (the heading is dark on light, about 16:1; the screenshot shows it). The helper therefore runs the contrast guideline at a pixel ratio of 1.0 **on the same 800 x 600 logical layout** as the other checks (a first version also changed the layout; corrected in #186, PMQ-01), where all 32 screen checks pass; on that same layout the default ratio of 3.0 still reports 1.23:1 for the S-02 Hebrew heading, and a test shows that the heading's glyphs never reach the floating button, so the colours are not covered (the cause inside Flutter's pixel matching is not found) and `test/core/theme/app_theme_contrast_test.dart` measures the theme colour pairs directly (all at least 4.5:1, light and dark). The TalkBack pass and a look at the real screens stay manual.

VoiceOver cannot be tested (no iOS device; PRD §12). Screen ownership: Daniel P-F02 and P-F04 (S-02 to S-04, S-10, guest page W-01 and W-02), Avishag P-F03 and P-F05 (S-05, S-06, notification settings), Lior P-F01 and P-F06 (sign-in, join, S-08 admin approval, AI draft review). Findings go to the owner as issues.

### 4.7 NFR-16 usability test (Lior coordinates)

The procedure, scenarios, consent and report are in `docs/testing/USABILITY_TEST_PLAN.md` and are not repeated here. **Proposed schedule** (the plan says Sprint 4, 10–23 Jan, on the release candidate):

| Step | Date |
|---|---|
| Recruit ≥ 6 people (5 needed, one spare), residents and guests, personal contacts | confirm by **Fri 8 Jan** |
| Pilot with 1–2 people on `v0.6.0` (U1, U4, U6; the guest flow is not complete yet) | **Sat 16 Jan** |
| **Sessions** (≈ 20 min each, 3 to 4 per evening) on `v1.0.0-rc1` with the demo restored before each (NFR-13) | **Wed 20 and Thu 21 Jan** |
| Report in `TEST_REPORTS.md` (T5-U), findings filed | **Fri 22 Jan** |

If P-F04.3 misses its 19 Jan target (delivery plan §7), U2 and U3 run on the build that has the guest page and the simulator state that exists, the report says so, and G4 is marked "not measured as planned" (never estimated). With fewer than 5 participants the report says so and G3/G4 are marked "not measured as planned" (usability plan §7).
The third PRD clause, "every error message states what happened and what to do next", is checked by a review of every error string in the ARB files (`lib/core/l10n/arb/`, Hebrew and English) against that rule, by Lior, on Wed 20 Jan, and by U3 in the test.

### 4.8 NFR-17 Hebrew RTL and formats (screen owners; Lior's review)

**Per screen (owner):** open it in Hebrew; check mirrored layout (icons and back arrows, progress and lists), mixed Hebrew/English/number text (names, times), text overflow, and that dates and times show the community time zone in `dd/MM` and 24-hour form. A widget test with the Hebrew locale for each screen, and the checklist ticked in the feature PR.
**State today (Feature Engineer, 22 Dec 2026):** Hebrew widget tests exist for sign-in, sign-up, the no-community landing, activity, the draft flow, home, settings and the demo banner; RTL direction is asserted in `sign_up_screen_test`, `home_screen_test`, `draft_flow_test` and `no_community_screen_test`; `dd/MM HH:mm` 24-hour is in `activity_screen.dart`, `permission_labels.dart` and `share_message.dart` (tested in `share_message_test.dart`) and `dd/MM/yyyy` in `draft_labels.dart`. **There are no golden tests and none are planned** (fonts differ per machine), so the visual review is manual. The FE's per-screen checklist, used here: language switched to Hebrew; layout mirrored (back arrow, list leading and trailing, bottom navigation order); email and password fields left-to-right inside RTL; dates `dd/MM HH:mm`, no AM/PM; numbers and mixed Hebrew–Latin text (names, emails) not scrambled; no clipped text at 200% font.
**Lior's review:** every screen once on the phone in Hebrew on `v1.0.0-rc1`, Tue 19 – Wed 20 Jan, with screenshots stored in `docs/testing/screenshots/` (no personal data), and the guest page in Hebrew RTL on the phone.
**Pass:** no screen fails; each failure is a finding for the screen's owner and is fixed by Thu 21 Jan. English is a Could and is not verified here.

### 4.9 NFR-04 and NFR-09 (feature owners; Lior checks)

- **NFR-04 by Fri 15 Jan:** each server feature's pgTAP proves that `anon` and `authenticated` cannot write the feature's tables, counters, status fields, invitations or events directly, and that a bad caller state is refused by the RPC. The baseline of the four shared tables and the catch-all (no table privilege, no PUBLIC EXECUTE on any function, the allow-list of client RPCs) is Lior's (`20_baseline_privileges_test.sql`, `22_default_execute_baseline_test.sql`). The plan's evidence is the green `Supabase pgTAP` job on `develop` at `v1.0.0-rc1` and a table of "feature, table, pgTAP file" in report T5-N04 (the PRD verification is "rule tests and manual attempts": one manual attempt per feature with the anon key from a REST client against the local stack, by the feature owner).
- **NFR-09 by Tue 19 Jan:** each Feature PRD lists the personal data its feature stores and why; Lior checks the lists against the schema (`select table_name, column_name` of all tables, compared with the lists) and reviews the guest page and S-06 against "the guest page never shows the resident's name, phone or address, only the community name; administrators see guest names in logs". Evidence: the comparison table in T5-N09.

## 5. Must NFRs that already have a task: what they still owe

These are carried by a submission feature (delivery plan §3). Each still has to produce the evidence of its PRD "verification" column; none has a separate measurement date unless stated.

| NFR | Task and owner | Evidence still owed, and by when |
|---|---|---|
| NFR-05 token security | P-F03.2 (Avishag), P-F04.2 (Daniel) | pgTAP of the digest-only match and of the owner-only link (K4 vectors exist); a check that no log or analytics line contains a token and the page sends `Referrer-Policy: no-referrer`; by the feature's PR |
| NFR-06 rate limits | INF #108 (Lior, helpers done), P-F04.5 (Daniel), P-F01.3 (Lior) | the scripted burst test: 40 requests on one invitation in a minute give 10 processed and 30 limited with one summary; 5 wrong join codes in an hour block the sixth; the per-IP limit stays **off** until #146 (the hosted header probe) so its burst test waits for #146; by **Tue 19 Jan** for the two limits that are on |
| NFR-07 atomic counter, TLS | P-F04.3 (Daniel) | the concurrency test (AC-08.4) and the 20-concurrent-denials case; by Tue 19 Jan |
| NFR-08 sessions | P-F01.2 (Lior), P-F05.3 (Avishag) | the 30-day idle rule (exactly 30 days restores, 30 days and 1 second does not) and sign-out removing the session and stored record are tested in `supabase_auth_repository_test.dart`; the pre-sign-out hook order, a throwing and a hanging hook in the same file and `pre_sign_out_hooks_test.dart`; **the device push-token removal is P-F05.3's and is not tested yet** (it plugs into `AppDependencies.preSignOutHooks`; owner Avishag, by the P-F05.3 PR); no secret in the app bundle: `test/core/secret_scan_test.dart` plus a grep of the release build for key patterns by Lior, Wed 20 Jan |
| NFR-11 fail closed | P-F04.3 (Daniel) | fault-injection suite (`porta.test_fault` steps, local test database only); by Tue 19 Jan |
| NFR-12 server clock | P-F02.2 (Daniel) | test with a wrong device clock; by Fri 8 Jan |
| NFR-14 offline | P-F02.2, P-F05.5 (Daniel, Avishag) | airplane-mode and throttling tests; one manual pass on the phone, Lior, Wed 20 Jan. **Gap found:** the PRD asks for a banner "Offline: last updated hh:mm" over the cached permission list and activity; the app has **no app-wide offline banner today** (offline is handled per action: "No connection" messages, S-12 "not reachable"; a network error never signs the user out, tested in `supabase_auth_repository_test.dart`, AC-14.41). The banner belongs to P-F02.2 and P-F05.5 (Q-7). **Update (#155, 22 Dec 2026):** the shared app-wide banner is now in the app shell (`lib/core/connectivity/`, a health check of the server every 30 s and on resume, banner after two failed checks in a row, never blocks); the per-screen offline states and the cached lists stay with P-F02.2 and P-F05.5 |
| NFR-18 Diagram 3 coverage | P-F04.3 (Daniel) | ≥ 25 backend scenarios recorded in the repository (G2); by Tue 19 Jan |
| NFR-19 link previews | P-F04.2 (Daniel) | the preview test in two messaging apps (manual, on the phone: WhatsApp and one other), screenshots without personal data; **Mon 18 Jan** |
| NFR-20 decision records | P-F01.3 (Lior) | pgTAP that the latest decision is stored with who and when and cannot be changed through the app; Fri 15 Jan |
| NFR-21 AI limits | P-F06.3 (Lior) | caps, kill switch, 8 s timeout tests; by Fri 22 Jan (the task's own date) |
| NFR-22 DartDoc, CI | every PR | CI (`Format, analyze, test`); nothing to schedule |

## 6. New work this plan needs (proposed tasks, no issue exists yet)

| Id | Task | Owner | Date | Why |
|---|---|---|---|---|
| N-1 | Demo-reset procedure: a reviewed SQL file that returns the demo environment to the seed state and removes test-session data from the feature tables | SE bot writes it (after P-F02.2, P-F03.2 and P-F05.2 tables exist); Lior runs it | procedure by Fri 8 Jan, extended with the feature tables by Tue 12 Jan | NFR-13 drill B cannot run without it; the seed (#76) only restores the shared tables |
| N-2 | Retention purge for access events and the account-deletion setup script, with pgTAP | SE bot (the E-08 table is Avishag's: the purge is written against her agreed schema and reviewed with her through the PD) | by Fri 15 Jan | NFR-10 has no mechanism today |
| N-3 | Measurement harness: a page-side timing mark contract for the guest page (NFR-01 (a)) and a small script that turns a HAR file into the NFR-02 numbers | Daniel (marks in the guest page); SE bot (script) | marks by Tue 12 Jan, script by Fri 8 Jan | makes the 50-trial and 10-load runs repeatable. The HAR script exists (`scripts/har_to_nfr02.py`, #152, §4.2); the page-side marks are still Daniel's |
| N-5 | `scripts/measure_cold_start.ps1`: the adb loop of §4.3 (force-stop, `am start -W`, 10 values to a CSV) | Feature Engineer (offered) | Fri 8 Jan | the NFR-03 rehearsal on `v0.5.0` |
| N-6 | Shared accessibility test helper (`meetsGuideline` guidelines, 200% text scale no-overflow) applied to S-01 to S-06 and S-12 | Feature Engineer (offered; not scheduled); each other owner adds their screens | helper Fri 8 Jan | NFR-15 and NFR-17 automated part |
| N-4 | Hosted INF.1 deployment dates: the first hosted deploy of `main` through the `Supabase deploy` workflow (needs #118, #120, #122 merged, the deploy identity #104, a release tag) | Lior (merges and identity); PD (release); SE bot (plan and verify) | **first hosted deploy by Sun 3 Jan (W2 target; local fallback per delivery plan §7)**, hosted restore drill Fri 15 Jan | the hosted dates ≤ 22 Jan the delivery plan §8 asks #79 to fix |

## 7. Report template (`docs/testing/TEST_REPORTS.md`)

```markdown
### T5-N<NN> · NFR-<NN> <name> · <date>

| Field | Value |
|---|---|
| Build | <app version / commit>, guest page <commit>, environment <hosted | local> |
| Device and browser | <model, Android, Chrome version, network profile> |
| Measured by | <name> |
| Method | <the method of NFR_VERIFICATION_PLAN §4.x, deviations> |
| Values | <all trials or loads, raw> |
| Result | <p95 / median / count against the threshold> → **PASS | FAIL | NOT RUN** (reason) |
| Findings | <issue links, owner, date> |
```

## 8. Open questions

| Id | Question | To |
|---|---|---|
| Q-1 | Which mid-range Android phone (2022 or later) is used for the measurements, and is it available on 8, 12, 15–16 and 19–21 Jan? | Lior |
| Q-2 | The guest page timing marks (`performance.mark` at the tap and at the result render): acceptable as the NFR-01 (a) method? | Daniel via Lior or the PD |
| Q-3 | App cold-start method: answered by the Feature Engineer (§4.3); confirm that the offline-with-stored-session case (≤ 3 s cap) is reported as a finding when over 3 s | Lior |
| Q-4 | Confirm the usability dates (Sat 16 Jan pilot, sessions Wed 20 and Thu 21 Jan) and the recruitment date (Fri 8 Jan) | Lior |
| Q-5 | Confirm N-1 to N-6 as tasks (issues and owners) | Lior via the PD |
| Q-7 | NFR-14 offline banner is not in the app: confirm it is part of P-F02.2 and P-F05.5 scope, or accept per-action messages and amend NFR-14 (a PRD change is Lior's) | Lior via the PD |
| Q-6 | Free-plan pausing: is a keep-alive needed for the demo days (NFR-13 availability)? | Lior |

## 9. Calendar (all dates 2027)

| Date | What |
|---|---|
| Sat 2 Jan | NFR-13 local restore drill |
| Sun 3 Jan | first hosted deploy (W2 target) |
| Fri 8 Jan | NFR-03 rehearsal (`v0.5.0`); usability recruitment confirmed; N-1 procedure; N-3 script; NFR-12 test |
| Tue 12 Jan | NFR-02 rehearsal; N-1 extended; N-3 marks |
| Fri 15 Jan | NFR-04 Must by; NFR-01 harness rehearsal; NFR-10 local; NFR-13 hosted drill; NFR-15 and NFR-17 owners' checklists; NFR-20 |
| Sat 16 Jan | usability pilot |
| Mon 18 Jan | NFR-19 preview test |
| Tue 19 – Wed 20 Jan | NFR-15 TalkBack pass; NFR-17 review; NFR-09 check; NFR-10 hosted; NFR-05/06/07/11/18 evidence on `develop` |
| Wed 20 Jan | NFR-01 and NFR-02 final; restore drill before the sessions; usability session 1 |
| Thu 21 Jan | NFR-03 final; usability session 2; accessibility and RTL fixes done |
| Fri 22 Jan | usability report; restore drill before the demo; all reports in `TEST_REPORTS.md` |
