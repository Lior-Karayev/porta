# Review Log

One entry per review round that matters: PRD revisions, Feature PRDs, and any **deep** review of critical logic (`docs/team/WORKFLOW.md`, Section 5). Light and focused reviews of ordinary changes stay in the PR conversation.

Detailed findings of a round may live in their own file in `docs/reviews/` (for example `CP0_REVIEWS.md`); this log is the index.

## Entry template

```markdown
### R<n> · YYYY-MM-DD · <what was reviewed>

| Field | Value |
|---|---|
| Subject | PR #… / commit … / document |
| Review level | light / focused / deep |
| Implementing agent | … |
| Reviewing agent(s) | … |
| Findings | n (critical / major / minor) — summary or link |
| Resolution | fixed in … / not adopted because … |
| Open after review | … |
```

## Entries

### R6 · 2026-12-17 · Q-25 / D-64 shared invitation-token vectors (PR #36, LIO-143)

| Field | Value |
|---|---|
| Subject | `test/fixtures/invitation_token_vectors.json`, `test/contracts/invitation_token_contract_test.dart` and `supabase/tests/database/90_invitation_token_contract_test.sql` (PR #36). Reviewed at head `6463f7a5dbbbcb735052449e54813418686f00a2`; the head changed afterwards by a merge of `main` (`29f8242`) and the F1 fix below, and the reviews of the new head are pending (LIO-191) |
| Review level | deep (critical logic, `AGENTS.md` §9: invitation tokens). Second-agent review by the CTO and the QA Lead; the author is the Database & Supabase Engineer |
| Implementing agent | Database & Supabase Engineer agent (Paperclip, Lior Co.), LIO-143 and LIO-191 |
| Reviewing agent(s) | CTO (technical and architectural, tier confirmation), LIO-183, `Verdict: APPROVE` at `6463f7a`. QA Lead (functional and requirements), LIO-184, `Verdict: APPROVE` at `6463f7a`. Both recomputed the three vectors independently (Python `urlsafe_b64encode` and `sha256` over the token text) and ran the pgTAP file with and without PR #38's helper migration, plus mutants (newline kept, padding kept, digest over raw bytes) that the file detects |
| Findings | CTO: 4 (F1 Low skip guard, F2 Medium pgTAP not in CI, F3 Low drift guard checks presence only, F4 Medium tier too low). QA Lead: 4 (F1 branch behind `main`, F2 tier line, F3 same as CTO F3, F4 same as CTO F2). No finding rated High. The tests cover token and digest format only (D-64); the invalid, expired, suspended, cancelled, exhausted and concurrent cases of §9 belong to the P-F03 and P-F04 feature tests, not to this PR |
| Resolution | CTO F1: the skip branch is now `fail()`, the "SB-11 Proposed" wording is updated, and the file is 17/17 against `main`'s migrations. CTO F4 / QA F2: PR description set to final tier High (matrix 3 × 1 = 3 Medium; minimum High, critical logic). QA F1: `main` merged into the branch (no rebase). CTO F2 / QA F4: not fixed here, a `.github/workflows/**` change that only Lior decides. CTO F3 / QA F3: not fixed (optional, Low) |
| Open after review | CI job that runs `supabase test db` (owner Lior, proposal by the CTO); drift guard that ties a token to its own digest (owner Database & Supabase Engineer, optional); fresh CTO and QA reviews on the new head |

### R5 · 2026-12-14 · Re-review of Feature PRDs P-F01 and P-F06 (PR #5, LIO-20)

| Field | Value |
|---|---|
| Subject | `docs/features/P-F01-authentication.md`, `docs/features/P-F06-ai-permission-creation.md`, `DECISION_LOG.md`, `SPRINT_PLAN.md` §10–11 and this log at head `312901505be605d1a4770d8610c37385eb41b6c0` (PR #5, revisions 2 and 2.1); the diff of `SPRINT_PLAN.md` against `origin/main` was checked (0 removed lines) |
| Review level | focused (requirements validation, documents only, no code run) |
| Implementing agent | Product Manager agent (Paperclip, Lior Co.), LIO-17 |
| Reviewing agent(s) | QA Lead agent (Paperclip, Lior Co.), LIO-20. Review comment on PR #5, not a merge approval |
| Findings | 6 non-blocking recommendations, no blocking finding: M-1 AC-13.15 history scan and re-scoping, M-2 how the demo flag is set (AC-14.17), M-3 one banner string per case, M-4 AC testability (sign-up layer, last authenticated use, admin reaches S-08), M-5 stale Revision 1 text and "PR #3 not merged" wording, M-6 this log. Earlier findings B-1..B-3 and N-1..N-7 were verified resolved |
| Verdict | **APPROVED FROM QA** at `3129015`. Lior merged PR #5 on 14 Dec 2026 (merge commit `34cedb8`) |
| Resolution | Fixed in the follow-up docs PR of LIO-22 (branch `pm/s01-prd-followup`): M-1..M-4 in the two PRDs, M-5 in `SPRINT_PLAN.md`, `DECISION_LOG.md` and both PRD §1 owner lines, M-6 in this entry. The severity recommendation (score 6) is already recorded in the PR #5 body. A QA check of the follow-up is part of its own PR |
| Open after review | None for PR #5. Closes R4 |

### R4 · 2026-12-14 · Feature PRDs P-F01 and P-F06 (PR #5, LIO-5)

| Field | Value |
|---|---|
| Subject | `docs/features/P-F01-authentication.md` and `docs/features/P-F06-ai-permission-creation.md` at `ab24738` (PR #5) |
| Review level | focused (requirements validation, documents only, no code run) |
| Implementing agent | Full-Stack Developer agent (Paperclip, Lior Co.), LIO-5 |
| Reviewing agent(s) | QA Lead agent (Paperclip, Lior Co.), LIO-10. Review comment on PR #5, not an approval |
| Findings | 10 (3 blocking, 7 non-blocking). Blocking: B-1 P-F06 slice needs an S-03 form and save path that no Sprint 01 task owns; B-2 "Sprint 01" is undefined and its dates and the M1/G9 claims contradict the Master PRD; B-3 P-F01 lists D-37 (Proposed) as a decision taken. Non-blocking: D-39/D-41 not cited (PR #3), template mapping of ACs and edge cases, AC-10.4 was retired in v2.0, local session trust boundary, reference time in `AiDraftService`, AC testability, housekeeping |
| Resolution | **Closed.** B-1 to B-3 and N-1 to N-7 were fixed in PRD revisions 2 and 2.1 (PR #5) and verified by the re-review R5 |
| Open after review | None (closed by R5). Verified at the time: 15 headings verbatim and in order, all cited IDs exist and are quoted correctly, D-38 and D-32 respected, deviations marked Proposed |

### R3 · 2026-11-26 · PR #2 completion (PRD v2.1)

| Field | Value |
|---|---|
| Subject | Team decisions, research findings, sprint capacity, usability test plan |
| Review level | light (documentation change, `AGENTS.md` §9) |
| Implementing agent | Claude Code (Opus 5.5) via Omnigent |
| Reviewing agent(s) | None delegated. Consistency checks were scripted by the implementing agent: names, decision statuses, dates, Sprint 1 estimate sums, PDF sections, Mermaid errors and right-margin overflow |
| Findings | Fixed during the checks: a leftover "provisional roles" phrase, and a Safari claim on the guest page that could not be tested |
| Open after review | Lior's human review is the next gate |

### R2 · 2026-11-25 · CP0 revision: PRD v2.0, agent policy, sprint plan

| Field | Value |
|---|---|
| Subject | Draft commit `3b535a1` on `cp0/scope-reduction` |
| Review level | focused (technical, UX, policy/security) |
| Implementing agent | Claude Code (Opus 5.5) via Omnigent |
| Reviewing agent(s) | Codex (technical), Antigravity (UX), Claude Code subagent (policy/security) |
| Findings | 40 (3 critical, 26 major, 11 minor) — [`CP0_REVISION_REVIEWS.md`](CP0_REVISION_REVIEWS.md) |
| Resolution | All critical and major findings fixed; detail parts of 3 findings deferred to Feature PRDs |
| Open after review | No re-review round was run on the fixes (proportional effort for a documentation checkpoint); Lior's human review is the next gate |

### R1 · 2026-11-21 · CP0: PRD v0.9 → v1.0

| Field | Value |
|---|---|
| Subject | PRD v0.9 (commit d7e7f7f), then v1.0 verification rounds; PR #1 |
| Review level | deep (whole requirements document) |
| Implementing agent | Claude (via Omnigent) |
| Reviewing agent(s) | Codex (technical feasibility), Antigravity (UX), Claude (security) |
| Findings | 27 (1 critical, 19 major, 7 minor) plus 2 new major findings in the verification round — [`CP0_REVIEWS.md`](CP0_REVIEWS.md) |
| Resolution | All resolved in v1.0 / v1.0.1; three suggestions deliberately not adopted (listed in `CP0_REVIEWS.md`) |
| Open after review | None blocking |
