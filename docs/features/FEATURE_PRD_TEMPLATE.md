# Feature PRD Template

Copy this file to `docs/features/P-F0x-<short-name>.md` **before the feature's first implementation task**. Every feature, P-F01 to P-F06, uses this template (D-41).

**Rules**
- Keep the **15 section headings exactly as written, in this order.** They match the Master PRD (`docs/prd/`), so reviewers can compare a feature with the Master PRD section by section.
- Keep it short. Cite Master PRD IDs (G-x, FR-xx, US-xx, AC-xx.y, S-xx, W-xx, E-xx, NFR-xx, A-xx, R-xx, Q-xx, D-xx) instead of copying text. Copy only what this feature needs.
- If a section does not apply, write "Not applicable: <one-line reason>". Do not delete the heading.
- If this Feature PRD disagrees with the Master PRD, raise a decision and update both. Do not let them drift apart.

---

# P-F0x — <Feature title>

| Field | Value |
|---|---|
| Feature ID | P-F0x |
| Master PRD version | e.g. v2.2 |
| Status | `DRAFT` · `APPROVED` · `IN_PROGRESS` · `READY_FOR_HUMAN_REVIEW` · `DONE` |
| Feature owner | <name (A/B/C)> |
| GitHub Issues | #… , #… |
| Last updated | YYYY-MM-DD |

## 1. Project Details and Team Members

Name the feature and who works on it. The **feature owner** keeps this document current and checks that the parts fit together (`docs/team/CONTRIBUTORS.md`).

P-F0x — <title>. Old feature IDs covered: F-xx, F-yy (Master PRD §7.6).

| Role | Contributor | Parts / tasks | AI agent |
|---|---|---|---|
| Feature owner | <name (A/B/C)> | … | Claude Code |
| Contributing developer | <name (A/B/C)> or "none" | … | … |

## 2. Product Summary and Vision

Two or three sentences: what this feature does for the user and how it fits Porta's vision.

<summary>

## 3. Problem and Need

The user problem this feature solves and why it matters. Cite the Master PRD problem statement where it applies.

<problem>

## 4. Target Audience and User Types

Which roles use this feature (Resident, Guest, Administrator, System), and what each may and may not do here.

| User type | May | May not |
|---|---|---|
| Resident | … | … |

## 5. Existing Solutions and Differentiation

One or two lines: how users handle this today (or what similar apps do), and what this feature does differently. Cite Master PRD §5 if it already covers this.

<existing solutions>

## 6. Goals and Success Metrics

The Master PRD goals (G-x) this feature supports, and how you will know it works: a measurable check for each.

| Goal | Success metric |
|---|---|
| G-x | e.g. "a resident creates a permission in under 60 seconds" |

## 7. Product Scope and Prioritization

What is in this feature and what is not. Split it into the **sprint slice** (what is delivered this sprint) and **later scope** (planned for later sprints, with the sprint). Give the milestone it counts toward (M1 MVP or M2 Porta v1.0). Out-of-scope items are named, not silently dropped.

| Item | Priority (Must/Should/Could) | Sprint slice or later (sprint) |
|---|---|---|
| … | Must | S2 slice |

Out of scope: …

## 8. Functional Requirements

The behaviour in plain language, then the Master PRD requirements it implements. Number new requirements only after a decision.

| FR | Summary | Priority |
|---|---|---|
| FR-xx | … | Must |

## 9. User Stories and Use Scenarios

The user stories (US-xx from the Master PRD, plus any story specific to this feature) and their **acceptance criteria** in Given / When / Then form. Mark each criterion **H** (happy path), **E** (error) or **X** (edge case), and name the test layer that proves it. Reuse Master PRD AC IDs; number new ones AC-xx.y under their story.

US-xx — As a …, I want …, so that …

| ID | Type (H/E/X) | Criterion | Test layer |
|---|---|---|---|
| AC-xx.1 | H | Given … when … then … | unit / widget / backend / integration / E2E / manual |

## 10. Screens and User Experience

Screens (S-xx, W-xx), their states (loading, empty, error, success) and navigation. Add right-to-left (Hebrew) and accessibility notes. Link the wireframes; redraw only what changes.

<screens>

## 11. Data and External Interfaces

Entities read and written (E-xx). API endpoints or functions: name, input, output, errors, and who calls them. Dependencies on other features (P-F0x) and on external services.

| Interface | Input | Output | Errors | Called by |
|---|---|---|---|---|
| … | … | … | … | … |

**Zero cost (mandatory, D-38):** for every external service, give its name, the free plan used, its free quota versus the expected usage, how charges are made impossible (no payment method, a hard quota error), and the behaviour when the quota runs out or the free offer changes. If no free option exists, write "zero-cost blocker" and link the GitHub Issue.

| Service | Free plan | Quota vs expected use | Why charges are impossible | When quota runs out |
|---|---|---|---|---|
| … | … | … | … | … |

## 12. Platforms and Device Capabilities

Platforms this feature is built and tested on (Android is the only verified platform, D-36) and any device capability it uses (camera, share sheet, push notifications, deep links, clipboard). Say what happens when a capability is missing or a permission is denied.

<platforms>

## 13. Non-Functional Requirements

The NFR-xx this feature must meet (performance, security, privacy, accessibility, reliability), each with how it is checked. Then the **testing requirements**: which tests prove the acceptance criteria, at which layer, who writes them, which negative cases apply (invalid, expired, suspended, cancelled, exhausted, concurrent), and the required review level (light / focused / deep) per `docs/team/WORKFLOW.md`.

| NFR | Requirement | How it is checked |
|---|---|---|
| NFR-xx | … | … |

Testing: <tests, layers, who writes them, negative cases, review level>

## 14. Assumptions, Constraints, Dependencies and Risks

Assumptions (A-xx), constraints (zero cost D-38, Android only D-36, sprint length), dependencies on other features or services, and risks (R-xx) with a mitigation. Include error and edge cases here: offline, slow network, double submission, concurrency, invalid input, permission denied, time zone/DST, service unavailable.

| Type | ID | Description | Mitigation / handling |
|---|---|---|---|
| Risk | R-xx | … | … |

## 15. Milestones and Open Questions

The planned sprint(s), the milestone (M1 or M2), the current status, open questions (Q-xx, using the next free number) and decisions taken (D-xx).

| Sprint | Planned deliverable | Status |
|---|---|---|
| S2 | … | … |

Open questions: Q-xx — …
Decisions: D-xx — …
