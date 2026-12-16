# Sprint Carryover Log

A permanent record of every sprint commitment that was **not completed** by the end of its sprint. Sprints end on their planned date. Unfinished work is never silently moved, extended or marked as complete.

**Rules**

- Add an entry on the sprint's last day for every commitment that is not `DONE`.
- Never delete or rewrite an earlier entry. If the plan changes again, add a follow-up line under "Team decision" with the date.
- The team decision is made by humans. An agent may propose a decision, but records it as *Proposed* until a human approves it.

## Entry template

```markdown
### CO-<sprint>-<n> · <short title> (Issue #…)

| Field | Value |
|---|---|
| 1. Original task and goal | … (sprint goal it served) |
| 2. Work completed | … (PRs, commits) |
| 3. Remaining work | … |
| 4. Why it was not finished | … |
| 5. Blockers and dependencies | … |
| 6. Impact on future work | … (which later tasks or milestones are affected) |
| 7. Recommended next step | … |
| 8. Responsible contributor | A / B / C |
| 9. Team decision | Carry over to Sprint N+1 · Reduce scope · Drop — decided by <name>, YYYY-MM-DD (D-xx if significant) |
```

## Entries

Entries for Sprint 01 (academic submission, 13–15 Dec 2026) follow the template.

### CO-01-1 · Original Sprint 1 vertical slice (M1) — not delivered

| Field | Value |
|---|---|
| 1. Original task and goal | `SPRINT_PLAN.md` §4, S1-02 and S1-05b–S1-13: a deployed slice from permission creation to a guest opening a simulated gate, with the backend decision (Q-09), seed script, invitation token, atomic gate-open, guest page, simulator and a scripted E2E test |
| 2. Work completed | Only what the 14 Dec reduced scope needed: app skeleton, CI, P-F01 local auth, P-F06 local drafts (PRs #6–#13). **No code for permissions, invitations, gate opening, guest page or simulator exists on `main` at `90d42d6`** |
| 3. Remaining work | All the S1 tasks above, plus a real backend |
| 4. Why it was not finished | The course submission of 15 Dec set a different scope (D-44, D-45). The original M1 slice was not worked on in this sprint |
| 5. Blockers and dependencies | Backend choice Q-09; owners A and B for P-F02–P-F05 (Q-18). **Update 15 Dec 2026:** both are resolved. Q-09: Supabase Free, no payment method, no paid fallback (D-34, Confirmed). Q-18: Daniel owns P-F02 and P-F04, Avishag owns P-F03 and P-F05 (D-57). Invitation-token storage, database write permissions and the shared interfaces are still open in GitHub issue #23 |
| 6. Impact on future work | Sprint 2 onward; the M2 date (30 Jan 2027) depends on it |
| 7. Recommended next step | Decide the backend (Q-09), then plan the permission and gate-open slice. **Update 15 Dec 2026:** Q-09 is decided (D-34); plan the slice with the owners of D-57 and settle the items in issue #23 first |
| 8. Responsible contributor | A + B for P-F02–P-F05, C for shared infrastructure. **Update 15 Dec 2026 (D-57):** A for P-F02 and P-F04, B for P-F03 and P-F05, C for shared infrastructure and the shared schema |
| 9. Team decision | *Proposed* by the QA Lead agent: carry over to the next sprint. Not decided by a human yet |

### CO-01-2 · P-F01 on a real backend

| Field | Value |
|---|---|
| 1. Original task and goal | P-F01 authentication and user management (FR-01…, PRD §7.1) |
| 2. Work completed | Sign-up, sign-in, sign-out, session restore, route guards, demo-only local backend (PR #9). 21 / 21 acceptance criteria pass in T1 |
| 3. Remaining work | A real backend implementation of `AuthRepository`, join community and approval (FR-02, FR-05), invitations, password reset, and every behaviour the PRD marks as later |
| 4. Why it was not finished | The 15 Dec slice is local and demo-only on purpose (D-46, D-49, D-53) |
| 5. Blockers and dependencies | Q-09 backend decision. **Update 15 Dec 2026:** resolved (D-34 Confirmed: Supabase Free, no payment method, no paid fallback). The shared project setup and the issue #23 decisions remain |
| 6. Impact on future work | P-F02–P-F05 need real users and communities |
| 7. Recommended next step | Write the backend adapter behind `AuthRepository` (the swap test `adapter_swap_test.dart` already exists) |
| 8. Responsible contributor | C |
| 9. Team decision | *Proposed*: carry over. Not decided by a human yet |

### CO-01-3 · P-F06 remote (Gemini) engine and deferred criteria

| Field | Value |
|---|---|
| 1. Original task and goal | P-F06 with Gemini as the primary engine (D-47), local engine as fallback |
| 2. Work completed | Local engine, draft store and editor (PR #10); adapter seam, request redaction, JSON reader, fallback service, tested with fakes (PR #11). The offline build makes no network call |
| 3. Remaining work | A real `RemoteDraftEngine` through Firebase AI Logic (D-55), the data-use notice (AC-13.29), Lior's free-plan check (AC-13.31), real-call checks. **Draft → permission conversion (AC-13.7)** needs P-F02 |
| 4. Why it was not finished | Lior reviews the demo first and then sets up Firebase (D-55). P-F02 is not built |
| 5. Blockers and dependencies | Firebase setup by Lior; P-F02 for AC-13.7 |
| 6. Impact on future work | Until then the product's "AI" feature runs on a basic offline parser |
| 7. Recommended next step | Set up Firebase on the free Spark plan with no billing account, then implement the engine behind the existing seam |
| 8. Responsible contributor | C (AC-13.7 with whoever picks up P-F02) |
| 9. Team decision | *Proposed*: carry over. Not decided by a human yet |

### CO-01-4 · Verification not done in Sprint 01

| Field | Value |
|---|---|
| 1. Original task and goal | Sprint-end verification (T1) |
| 2. Work completed | Everything listed as run in T1 |
| 3. Remaining work | Run on a physical Android device or emulator (the debug APK was built but not launched); usability test (`USABILITY_TEST_PLAN.md`); NFR measurements |
| 4. Why it was not finished | Time before the 15 Dec deadline; no device or emulator in the QA environment |
| 5. Blockers and dependencies | A device or emulator |
| 6. Impact on future work | Device-only defects (keyboard, back button, storage) could still exist |
| 7. Recommended next step | Run the Sprint 02 demo build on an Android device before the next submission |
| 8. Responsible contributor | C |
| 9. Team decision | *Proposed*: carry over. Not decided by a human yet |
