### 2026-12-21 · Post-merge QA follow-ups of #170 and #174 (#186)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #186 (post-merge QA of #163, #166, #170 and #174) |
| Work completed | PMQ-01: the contrast check of the accessibility helper keeps the 800 x 600 logical layout when it changes the pixel ratio to 1.0, so it measures the layout of the other guidelines; S-02 in Hebrew passes there and still reports 1.23:1 at the default ratio of 3.0, and a new test shows that the heading text does not sit under the floating button. PMQ-02: `scripts/measure_cold_start.ps1` runs `adb` with a relaxed error preference, so a stderr line (`daemon not running`) no longer ends the script in Windows PowerShell 5.1; its `-SelfTest` now runs the whole script against a fake adb that writes to stderr. PMQ-08: an online run with a FAIL or NOT VALID EVIDENCE verdict exits 1 (an incomplete run still exits 2). PMQ-07: the 200 % check of S-02, S-06 and S-12 now proves that their primary controls can be reached. PMQ-05: the three work logs of #153, #154 and #172 are dated 21 Dec 2026 (W1), and so are the plan texts |
| Decisions | none |
| Problems encountered | The cause of the S-02 Hebrew report is still not found inside Flutter: a probe showed that the contrast guideline can also miss faint text when it runs a second time in the same test, so the helper must be called once per test (its own negative control is split into two tests). The first version of #172 had hidden the report by changing the layout, not explained it |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; the script self-test on Windows PowerShell 5.1, with a negative control (the old behaviour fails it) |
| Commits / PR | branch `feature/186-postmerge-qa-followups` (PR "Closes #186") |
