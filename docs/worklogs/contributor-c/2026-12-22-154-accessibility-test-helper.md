### 2026-12-22 · NFR-15/17: shared accessibility test helper (N-6, #154)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · review: `porta-project-director` |
| GitHub Issue | #154 (NFR verification plan, #148) |
| Work completed | `test/helpers/accessibility.dart`: `registerScreenAccessibilityTests` (per screen, English and Hebrew: Android tap-target guideline, labeled tap-target guideline, 200% font with no overflow and the primary actions reachable by scrolling), `expectMeetsAccessibilityGuidelines` (optional contrast), `expectUsableAtLargeText`; `test/accessibility/screens_accessibility_test.dart` applies it to S-01 (sign in, sign up), S-02, S-03, S-04, S-05, S-06 and S-12; the helper has its own tests that make it fail on a 24 dp target, an unlabeled control, an overflowing row, a missing and a covered action, and low contrast |
| Decisions | none |
| Problems encountered | A lazy list does not build an action that is far down, so the helper scrolls to it before checking. `textContrastGuideline` finds one failure, S-02 in Hebrew (1.23:1), so contrast stays off by default and the finding is in the plan for the screen owner |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop; 32 screen checks and 8 helper checks pass; the TalkBack pass and the focus order stay manual (plan §4.6) |
| Commits / PR | branch `feature/154-a11y-test-helper` (PR "Closes #154") |
