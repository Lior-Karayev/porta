# Porta — Contributor Registry

Every AI agent reads this file at session start (`AGENTS.md`, Section 2). Update it whenever responsibilities change, and record the decision in `docs/decisions/DECISION_LOG.md`.

**Status of this registry:** names, letters (A, B, C) and GitHub accounts are **confirmed** (decision D-24; the accounts were confirmed by Lior Karayev as project coordinator on 26 Nov 2026, so Q-01 is resolved). Do not ask the contributors to confirm them again. The **feature ownership** below (D-39) replaces D-24's layer-based areas. It is Proposed, and acknowledgement from Daniel and Avishag is pending.

## Contributors

| | Contributor A | Contributor B | Contributor C |
|---|---|---|---|
| **Name** | **Daniel Benfusi** | **Avishag Yonatan** | **Lior Karayev** |
| **GitHub username** | `XVortXx` | `avishagyonatan-design` | `Lior-Karayev` (repository owner) |
| **Feature ownership (D-39)** | P-F02–P-F05, together with Avishag (individual split open, Q-18) | P-F02–P-F05, together with Daniel (individual split open, Q-18) | Shared infrastructure, Home and navigation, P-F01, P-F06 |
| **AI development tools** | Claude Code | Claude Code | Omnigent, using Claude Code, Codex and Antigravity through approved first-party accounts |
| **Repository role** | Merge authority: none; submits work through PRs, which Lior reviews and merges at any tier (`AGENTS.md` §4.1 rule 4). The designated merge agent never merges them | Merge authority: none; submits work through PRs, which Lior reviews and merges at any tier (`AGENTS.md` §4.1 rule 4). The designated merge agent never merges them | **Merge authority for `main`**: merges every High-risk PR himself, and also every PR by a human contributor other than Lior (Daniel, Avishag, any future team member, and PRs from their agents or tools), at any tier. Low- and Medium-risk PRs by Lior or by Lior's agents may also be merged by the designated merge agent (see `AGENTS.md` §4, D-42), except a PR that the designated merge agent authored itself (opened, or pushed a commit to), which Lior merges at any tier |

A GitHub account is a coordination fact recorded by the project coordinator. It is still not proof of who is directing an AI session: agents follow the session-start procedure in `AGENTS.md`, Section 2, and never infer the human from the account alone.

| GitHub account | Repository permission | Human owner |
|---|---|---|
| `Lior-Karayev` | admin (owner) | Lior Karayev |
| `XVortXx` | write | Daniel Benfusi |
| `avishagyonatan-design` | write | Avishag Yonatan |

## Feature ownership (D-39)

Since 14 Dec 2026, Porta is developed **by feature**. This is a permanent, project-wide change to how the team works, introduced for the course. It is not a temporary collaboration. A feature owner builds their feature end to end (Flutter screens, backend logic, data, tests) and keeps its Feature PRD current. Every contributor must understand the code they write and, at a high level, the complete execution flow of each feature they touch.

**Status:** Proposed. Lior approved it in Paperclip on 14 Dec 2026 (LIO-2), and it is confirmed when Lior merges the PR that records it. **Acknowledgement pending (Daniel, Avishag).**

| Owner | Owns |
|---|---|
| **Lior Karayev (C)** | Shared infrastructure (project skeleton, shared backend setup, CI, deployment, seed scripts) · Home screen and navigation · **P-F01** Authentication and user management · **P-F06** AI-assisted permission creation |
| **Daniel Benfusi (A) and Avishag Yonatan (B), together** | **P-F02** Permission management · **P-F03** Guest invitations and sharing · **P-F04** Guest access and simulated gate · **P-F05** Activity history and notifications |

- **Who owns which of P-F02–P-F05 is still open (Q-18).** Daniel and Avishag decide it together, and it is recorded here once agreed. Until then, no feature in P-F02–P-F05 is assigned to Daniel or Avishag alone.
- **CI is shared infrastructure, and every CI change is High risk** (`AGENTS.md` §4.2): Lior merges it himself, whoever wrote it.
- Reviewer sets and mergers for every kind of author (Lior, one of Lior's agents such as the Product Manager, Daniel or Avishag) are in the table in `AGENTS.md` §4.3.
- A change to another owner's feature, or to shared infrastructure, follows `AGENTS.md` §2: name the feature owner, explain why, coordinate, and record any approved reassignment below.
- Not changed by D-39: merge authority (`AGENTS.md` §4, D-42), and usability test coordination, which stays provisional with Lior (Q-02, still open).

### Previous model (superseded by D-39)

Until 14 Dec 2026, responsibility was assigned by technology layer (D-24): A = Flutter and UX, B = backend and data, C = guest experience, integration and QA. Each feature had a "human coordinator", proposed for confirmation at Sprint 1 planning. That proposal was never confirmed, and feature ownership now replaces it, so it no longer applies. The full earlier text is in Git history.

## Current GitHub Issues

None have been created yet. Issues are created at the start of Sprint 1 (`docs/sprints/SPRINT_PLAN.md`). List each contributor's open Issues here or link to a filtered Issue view.

## Approved responsibility changes

| Date | Change | Reason | Approved by | Decision ID |
|---|---|---|---|---|
| 2026-11-26 | Roles A, B and C assigned to Daniel Benfusi, Avishag Yonatan and Lior Karayev | Team confirmation of the provisional allocation | Lior (for the team) | D-24 |
| 2026-11-26 | GitHub accounts recorded: `XVortXx` (Daniel), `avishagyonatan-design` (Avishag), `Lior-Karayev` (Lior) | Confirmed by the project coordinator | Lior Karayev | D-24 (Q-01 resolved) |
| 2026-12-14 | Technology-layer ownership (A Flutter/UX, B backend/data, C integration/QA) replaced by feature ownership: Lior owns shared infrastructure, Home and navigation, P-F01 and P-F06; Daniel and Avishag together own P-F02–P-F05 (individual split open, Q-18) | Course-driven, project-wide move to feature-based development | Lior (in Paperclip, LIO-2); **Proposed** until Lior merges the PR; acknowledgement pending (Daniel, Avishag) | D-39 |
