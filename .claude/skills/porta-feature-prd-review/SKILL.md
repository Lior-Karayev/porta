---
name: porta-feature-prd-review
description: Review a new or changed Porta Feature PRD for a submission feature (P-F0x.n) against the 15-section template (D-41), its parent Master PRD epic, the no-double-counting rule, decisions and shared contracts before implementation starts. Use when asked to review or prepare a Feature PRD, or when a feature issue has no approved PRD.
---

# Feature PRD review

## Academic structure (confirmed by the TA, 19 Dec 2026)

- The Master PRD features P-F01–P-F06 are **epics**; they stay unchanged. Decomposing them needs no Master PRD change.
- A **submission feature** `P-F0x.n` is a small, independently demonstrable and testable part of one epic (or of INF, shared infrastructure, only when it is user-visible). `.1` is the slice submitted on 15 Dec. File: `docs/features/P-F0x.n-<slug>.md`.
- Backend integration of a capability counts as its own feature. Login, registration and password recovery together are **one** authentication feature.
- Never count submitted functionality twice (`docs/sprints/DELIVERY_PLAN_2027.md` §2 lists what was submitted).
- Implementation tasks and technical subtasks are never academic features.

Rules: a Feature PRD exists before the first implementation task (AGENTS.md §3). Headings are the 15 Master headings, word for word and in order (D-41, `docs/features/FEATURE_PRD_TEMPLATE.md`): 1 Project Details and Team Members · 2 Product Summary and Vision · 3 Problem and Need · 4 Target Audience and User Types · 5 Existing Solutions and Differentiation · 6 Goals and Success Metrics · 7 Product Scope and Prioritization · 8 Functional Requirements · 9 User Stories and Use Scenarios · 10 Screens and User Experience · 11 Data and External Interfaces · 12 Platforms and Device Capabilities · 13 Non-Functional Requirements · 14 Assumptions, Constraints, Dependencies and Risks · 15 Milestones and Open Questions. A section that does not apply says `Not applicable: <reason>`. A PRD stays DRAFT until Lior approves it (D-61).

## Check (cite section numbers)

1. Structure: 15 headings exact; header block names the id `P-F0x.n`, **parent epic**, owner (the epic owner, D-39/D-57), status, version.
2. Traceability: lists the Master PRD FRs (`docs/prd/src/04-group-B2.html`), user stories and screens it covers, and only from its parent epic; nothing outside the Master scope without a Master-edit decision.
3. Independently demonstrable and testable: a demo script a student can run alone in the submission week; acceptance criteria testable (given/when/then or measurable); fits in one week.
4. No double counting: the behaviour it demonstrates is not in a submitted slice (`.1` or any Submitted/Accepted feature on the board). A backend version of a submitted local slice is valid only as backend integration (server persistence, server enforcement, multi-device), and the PRD says what is new.
5. Contracts (§11): every table, RPC, token, event, id, enum, error code and config name is in `docs/architecture/CONTRACTS.md` or proposed there with an owner; consumers listed; enum casing and UTC/time-zone rules stated.
6. Dependencies (§14): blocked-by features and INF tasks exist as issues; what can be built before they land (fakes, local adapter) is stated.
7. NFRs (§13): security, privacy, performance, accessibility, Hebrew RTL.
8. Risks and open questions (§14–15) have owners and dates.

## Output

Verdict (ready for implementation / needs changes), findings with section refs and severity × likelihood, and missing contract entries as delegation issues for the contract owner. A Feature PRD change is a docs change (Low minimum) unless it changes Master scope or a shared contract.
