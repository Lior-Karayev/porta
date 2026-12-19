# Porta — Contributor Registry

Every AI agent reads this file at session start (`AGENTS.md`, Section 2). Update it whenever responsibilities change, and record the decision in `docs/decisions/DECISION_LOG.md`.

**Status of this registry:** names, letters (A, B, C) and GitHub accounts are **confirmed** (decision D-24; the accounts were confirmed by Lior Karayev as project coordinator on 26 Nov 2026, so Q-01 is resolved). Do not ask the contributors to confirm them again. The **feature ownership** below (D-39) replaces D-24's layer-based areas. It is Confirmed (D-39, PR #3 merged by Lior, 14 Dec 2026); acknowledgement by Daniel and Avishag is pending. The individual split of P-F02–P-F05 is **Confirmed** by D-57 (Lior, 15 Dec 2026): Daniel and Avishag confirmed it to Lior (LIO-59, 15 Dec 2026); written confirmation link pending.

## Contributors

| | Contributor A | Contributor B | Contributor C |
|---|---|---|---|
| **Name** | **Daniel Benfusi** | **Avishag Yonatan** | **Lior Karayev** |
| **GitHub username** | `XVortXx` | `avishagyonatan-design` | `Lior-Karayev` (repository owner) |
| **Feature ownership (D-39)** | **P-F02** Permission management and **P-F04** Guest access and simulated gate (D-57) | **P-F03** Guest invitations and sharing and **P-F05** Activity history and notifications (D-57) | Shared infrastructure (including the shared schema and, since 19 Dec 2026, the rate-limiting infrastructure used by P-F01 and P-F04), Home and navigation, P-F01, P-F06 (D-57) |
| **AI development tools** | Claude Code | Claude Code | Omnigent, using Claude Code, Codex and Antigravity through approved first-party accounts |
| **Repository role** | Merge authority: none; submits work through PRs, which Lior reviews and merges at any tier (`AGENTS.md` §4.1 rule 4). The designated merge agent never merges them | Merge authority: none; submits work through PRs, which Lior reviews and merges at any tier (`AGENTS.md` §4.1 rule 4). The designated merge agent never merges them | **Merge authority for `main`**: merges every High-risk PR himself, except a High PR whose tier comes only from its subject matter, which the designated merge agent may merge under `AGENTS.md` §4.3A (D-58); he also merges every PR by a human contributor other than Lior (Daniel, Avishag, any future team member, and PRs from their agents or tools), at any tier. Low- and Medium-risk PRs by Lior or by Lior's agents may also be merged by the designated merge agent (see `AGENTS.md` §4, D-42), except a PR that the designated merge agent authored itself (opened, or pushed a commit to), which Lior merges at any tier |

A GitHub account is a coordination fact recorded by the project coordinator. It is still not proof of who is directing an AI session: agents follow the session-start procedure in `AGENTS.md`, Section 2, and never infer the human from the account alone.

| GitHub account | Repository permission | Human owner |
|---|---|---|
| `Lior-Karayev` | admin (owner) | Lior Karayev |
| `XVortXx` | write | Daniel Benfusi |
| `avishagyonatan-design` | write | Avishag Yonatan |

## Feature ownership (D-39)

Since 14 Dec 2026, Porta is developed **by feature**. This is a permanent, project-wide change to how the team works, introduced for the course. It is not a temporary collaboration. A feature owner builds their feature end to end (Flutter screens, backend logic, data, tests) and keeps its Feature PRD current. Every contributor must understand the code they write and, at a high level, the complete execution flow of each feature they touch.

**Status:** Confirmed (D-39). Lior approved it in Paperclip on 14 Dec 2026 (LIO-2) and merged PR #3, which records it. **Acknowledgement pending (Daniel, Avishag).** The split of P-F02–P-F05 between them is recorded in D-57 (below).

| Owner | Owns |
|---|---|
| **Lior Karayev (C)** | Shared infrastructure, **including the shared schema** (project skeleton, shared backend setup, CI, deployment, seed scripts) · Home screen and navigation · **P-F01** Authentication and user management · **P-F06** AI-assisted permission creation |
| **Daniel Benfusi (A)** | **P-F02** Permission management · **P-F04** Guest access and simulated gate |
| **Avishag Yonatan (B)** | **P-F03** Guest invitations and sharing · **P-F05** Activity history and notifications |

- **Who owns which of P-F02–P-F05 is decided (D-57, Q-18 resolved, Lior, 15 Dec 2026).** Daniel owns P-F02 and P-F04; Avishag owns P-F03 and P-F05. **Each feature owner implements their own feature. Lior's agents must not implement P-F02–P-F05 on their behalf.** (Carve-out, 19 Dec 2026, see the change log: the rate-limiting infrastructure is shared infrastructure owned by Lior and built by the Database & Supabase Engineer; Daniel integrates it into P-F04.) **Each feature owner is responsible for their feature's database migrations**, coordinated with Lior on shared infrastructure and schema (which stay Lior's).
- **Written confirmations.** Lior stated on 15 Dec 2026 (LIO-59) that Daniel and Avishag both confirmed the split to him. A search of the comments on PRs #17, #18, #20, #21 and #22 and issue #23 found **no written confirmation by Daniel (`XVortXx`) or Avishag (`avishagyonatan-design`)**: confirmed to Lior (LIO-59, 15 Dec 2026); written confirmation link pending. It is added here, in D-57 and in the owner rows of the Feature PRDs when one exists.
- **CI is shared infrastructure, and every CI change is High risk** (`AGENTS.md` §4.2), whoever wrote it. CI workflow, CODEOWNERS, ruleset, Actions-permission and required-merge-check changes are reserved categories of `AGENTS.md` §4.3A (D-58), so Lior merges them himself, whoever wrote them.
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
| 2026-12-14 | Technology-layer ownership (A Flutter/UX, B backend/data, C integration/QA) replaced by feature ownership: Lior owns shared infrastructure, Home and navigation, P-F01 and P-F06; Daniel and Avishag together own P-F02–P-F05 (individual split open, Q-18) | Course-driven, project-wide move to feature-based development | Lior (in Paperclip, LIO-2); **Confirmed** (PR #3 merged by Lior, 14 Dec 2026); acknowledgement pending (Daniel, Avishag) | D-39 |
| 2026-12-15 | Individual split of P-F02–P-F05 recorded: Daniel Benfusi owns P-F02 and P-F04; Avishag Yonatan owns P-F03 and P-F05; Lior keeps P-F01, P-F06 and shared infrastructure including the shared schema. Each feature owner implements their own feature and is responsible for its database migrations, coordinated with Lior. Resolves Q-18 | Lior stated that Daniel and Avishag confirmed (LIO-59, 15 Dec 2026); written confirmation link pending | Lior (in Paperclip, LIO-59); **Confirmed** | D-57 (refines D-39) |
| 2026-12-19 | Rate-limiting infrastructure for P-F04.5 (rate counters, limit checks, RATE_LIMITED summary store, trusted client-IP rule of D-68; also used by the P-F01.3 join-code limit) moved from Daniel to shared infrastructure (Lior), implemented by the laptop Database & Supabase Engineer. Daniel keeps P-F04 and owns the integration of rate limiting in the guest and gate flows (P-F04.5) | Spread Daniel's Must load (R-21); one limiter shared by P-F01 and P-F04 | Lior Karayev (issue #73) | Proposed amendment of D-57; Confirmed by Lior's merge of PR #41; DECISION_LOG row added in the post-merge docs follow-up (#99) after #35 and #40 merge, to avoid ID and text conflicts; acknowledgement pending (Daniel) |
