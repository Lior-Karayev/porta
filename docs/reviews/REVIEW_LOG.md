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

### R4 · 2026-12-14 · Feature PRDs P-F01 and P-F06 (PR #5, LIO-5)

| Field | Value |
|---|---|
| Subject | `docs/features/P-F01-authentication.md` and `docs/features/P-F06-ai-permission-creation.md` at `ab24738` (PR #5) |
| Review level | focused (requirements validation, documents only, no code run) |
| Implementing agent | Full-Stack Developer agent (Paperclip, Lior Co.), LIO-5 |
| Reviewing agent(s) | QA Lead agent (Paperclip, Lior Co.), LIO-10. Review comment on PR #5, not an approval |
| Findings | 10 (3 blocking, 7 non-blocking). Blocking: B-1 P-F06 slice needs an S-03 form and save path that no Sprint 01 task owns; B-2 "Sprint 01" is undefined and its dates and the M1/G9 claims contradict the Master PRD; B-3 P-F01 lists D-37 (Proposed) as a decision taken. Non-blocking: D-39/D-41 not cited (PR #3), template mapping of ACs and edge cases, AC-10.4 was retired in v2.0, local session trust boundary, reference time in `AiDraftService`, AC testability, housekeeping |
| Resolution | Open. The PM fixes the PRDs in a separate task. B-1 to B-3 need a quick re-review of the diff |
| Open after review | Blocking findings B-1 to B-3. Verified: 15 headings verbatim and in order, all cited IDs exist and are quoted correctly, D-38 and D-32 respected, deviations marked Proposed |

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
