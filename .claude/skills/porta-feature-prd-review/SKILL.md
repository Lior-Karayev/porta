---
name: porta-feature-prd-review
description: Review a new or changed Porta Feature PRD against the 15-section template (D-41), the Master PRD, decisions and shared contracts before implementation starts. Use when asked to review or prepare a Feature PRD, or when a feature issue has no approved PRD.
---

# Feature PRD review

Rules: every implemented feature needs its own Feature PRD before the first implementation task (AGENTS.md §3, CP0 C2). Headings are the 15 Master headings, word for word and in order (D-41, `docs/features/FEATURE_PRD_TEMPLATE.md`): 1 Project Details and Team Members · 2 Product Summary and Vision · 3 Problem and Need · 4 Target Audience and User Types · 5 Existing Solutions and Differentiation · 6 Goals and Success Metrics · 7 Product Scope and Prioritization · 8 Functional Requirements · 9 User Stories and Use Scenarios · 10 Screens and User Experience · 11 Data and External Interfaces · 12 Platforms and Device Capabilities · 13 Non-Functional Requirements · 14 Assumptions, Constraints, Dependencies and Risks · 15 Milestones and Open Questions. A section that does not apply says `Not applicable: <reason>`. A PRD stays DRAFT until Lior approves it (D-61).

## Check (cite section numbers)

1. Structure: 15 headings exact; header block (owner, status, version, links).
2. Traceability: FR ids map to Master PRD FRs (`docs/prd/src/04-group-B2.html`); screens to S-/W- ids; nothing outside the Master scope without a Master-edit decision.
3. Independently demonstrable: a slice a student can demo alone in the submission week; acceptance criteria testable (given/when/then or measurable).
4. No double counting: the slice is not functionality already submitted (check `docs/sprints/SPRINT_01_SUBMISSION.md` and Released/Submitted items on the board).
5. Contracts (§11): every table, RPC, token, event, id, enum, error code and config name it uses is in `docs/architecture/CONTRACTS.md` or proposed there with an owner; consumers listed; enum casing and UTC/time-zone rules stated.
6. Dependencies (§14): blocked-by items exist as issues; what can be built before the dependency lands (fakes, local adapter) is stated.
7. NFRs (§13): security, privacy, performance, accessibility, Hebrew RTL.
8. Risks and open questions (§14–15) have owners and dates.

## Output

Verdict (ready for implementation / needs changes), findings with section refs and severity × likelihood, and missing contract entries as delegation issues for the contract owner. A Feature PRD change is a docs change (Low minimum) unless it changes Master scope or a shared contract.
