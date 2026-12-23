# Porta — Contributor Registry

Every AI agent reads this file at session start (`AGENTS.md`, Section 2). Update it whenever responsibilities change, and record the decision in `docs/decisions/DECISION_LOG.md`.

**Status of this registry:** names, letters (A, B, C) and GitHub accounts are **confirmed** (decision D-24; the accounts were confirmed by Lior Karayev as project coordinator on 26 Nov 2026, so Q-01 is resolved). Do not ask the contributors to confirm them again. The **feature ownership** below (D-39) replaces D-24's layer-based areas. It is Confirmed (D-39, PR #3 merged by Lior, 14 Dec 2026). The individual split of P-F02–P-F05 is **Confirmed** by D-57 (Lior, 15 Dec 2026). Daniel and Avishag confirmed both in writing on issue #23 (comments [7750756313](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7750756313) and [7762805086](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7762805086)).

## Contributors

| | Contributor A | Contributor B | Contributor C |
|---|---|---|---|
| **Name** | **Daniel Benfusi** | **Avishag Yonatan** | **Lior Karayev** |
| **GitHub username** | `XVortXx` | `avishagyonatan-design` | `Lior-Karayev` (repository owner) |
| **Feature ownership (D-39)** | **P-F02** Permission management and **P-F04** Guest access and simulated gate (D-57) | **P-F03** Guest invitations and sharing and **P-F05** Activity history and notifications (D-57) | Shared infrastructure (including the shared schema and, since 19 Dec 2026, the rate-limiting infrastructure used by P-F01 and P-F04), Home and navigation, P-F01, P-F06 (D-57) |
| **AI development tools** | Claude Code; development agents on their own machine (own tools and accounts, D-84) | Claude Code; development agents on their own machine (own tools and accounts, D-84) | Orca on the desktop (Project Director `porta-project-director`, Feature Engineer `porta-feature-engineer`, Supabase Engineer `porta-supabase-engineer`; D-76) and Omnigent, using Claude Code and Antigravity through approved first-party accounts (these agents never use Codex or OpenAI models, D-84) |
| **Repository role** | May merge ordinary PRs into `develop` once the required checks are green (D-79); may not merge into `main` (`AGENTS.md` §4.2) | May merge ordinary PRs into `develop` once the required checks are green (D-79); may not merge into `main` (`AGENTS.md` §4.2) | May merge eligible PRs into `develop` and into `main`; the only one who takes or approves the reserved actions that are not merges, and the only merger of the Lior-only cases (`AGENTS.md` §4.2, §4.4). The Project Director, acting through his account, may also merge eligible PRs into `develop` and `main`, reserved content included, unless the score is High (D-86) |

A GitHub account is a coordination fact recorded by the project coordinator. It is still not proof of who is directing an AI session: agents follow the session-start procedure in `AGENTS.md`, Section 2, and never infer the human from the account alone.

| GitHub account | Repository permission | Human owner |
|---|---|---|
| `Lior-Karayev` | admin (owner) | Lior Karayev |
| `XVortXx` | write | Daniel Benfusi |
| `avishagyonatan-design` | write | Avishag Yonatan |

## Feature ownership (D-39)

Since 14 Dec 2026, Porta is developed **by feature**. This is a permanent, project-wide change to how the team works, introduced for the course. It is not a temporary collaboration. A feature owner builds their feature end to end (Flutter screens, backend logic, data, tests) and keeps its Feature PRD current. Every contributor must understand the code they write and, at a high level, the complete execution flow of each feature they touch.

**Status:** Confirmed (D-39). Lior approved it in Paperclip on 14 Dec 2026 (LIO-2) and merged PR #3, which records it. Daniel and Avishag acknowledged it in writing on issue #23 (comments 7750756313 and 7762805086). The split of P-F02–P-F05 between them is recorded in D-57 (below).

| Owner | Owns |
|---|---|
| **Lior Karayev (C)** | Shared infrastructure, **including the shared schema** (project skeleton, shared backend setup, CI, deployment, seed scripts) · Home screen and navigation · **P-F01** Authentication and user management · **P-F06** AI-assisted permission creation |
| **Daniel Benfusi (A)** | **P-F02** Permission management · **P-F04** Guest access and simulated gate |
| **Avishag Yonatan (B)** | **P-F03** Guest invitations and sharing · **P-F05** Activity history and notifications |

- **Who owns which of P-F02–P-F05 is decided (D-57, Q-18 resolved, Lior, 15 Dec 2026).** Daniel owns P-F02 and P-F04; Avishag owns P-F03 and P-F05. **Each feature owner implements their own feature. Lior's agents must not implement P-F02–P-F05 on their behalf.** (Carve-out, 19 Dec 2026, see the change log: the rate-limiting infrastructure is shared infrastructure owned by Lior and built by the Database & Supabase Engineer; Daniel integrates it into P-F04.) **Each feature owner is responsible for their feature's database migrations**, coordinated with Lior on shared infrastructure and schema (which stay Lior's).
- **Written confirmations.** Daniel (`XVortXx`) and Avishag (`avishagyonatan-design`) confirmed the split in writing on issue #23: comments [7750756313](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7750756313) and [7762805086](https://github.com/Lior-Karayev/porta/issues/23#issuecomment-7762805086).
- **CI is shared infrastructure, and every CI change is High risk** (`AGENTS.md` §4.3), whoever wrote it. CI workflow, CODEOWNERS, ruleset and repository-protection changes are reserved categories (`AGENTS.md` §4.4), merged only by Lior or, without a High score, by the Project Director (D-86).
- Who may merge, and the review each risk class needs, are in `AGENTS.md` §4.2–§4.3.
- A change to another owner's feature, or to shared infrastructure, follows `AGENTS.md` §2: name the feature owner, explain why, coordinate, and record any approved reassignment below.
- Not changed by D-39: usability test coordination, which stays provisional with Lior (Q-02, still open). Merge authority is set by `AGENTS.md` §4 (D-72).

### Previous model (superseded by D-39)

Until 14 Dec 2026, responsibility was assigned by technology layer (D-24): A = Flutter and UX, B = backend and data, C = guest experience, integration and QA. Each feature had a "human coordinator", proposed for confirmation at Sprint 1 planning. That proposal was never confirmed, and feature ownership now replaces it, so it no longer applies. The full earlier text is in Git history.

## Current GitHub Issues

Work is tracked in [GitHub Issues](https://github.com/Lior-Karayev/porta/issues) and the GitHub Project **"Porta — Product & Engineering"**, which is the team's work queue (`AGENTS.md` §4, D-72). Tasks are owned through the Project field `Implementer`, not GitHub assignees; agents find, claim and update them with the skill `porta-task-workflow` (`AGENTS.md` §4.6, D-80). Setup per machine: [`CONTRIBUTOR_SETUP.md`](CONTRIBUTOR_SETUP.md).

## Approved responsibility changes

| Date | Change | Reason | Approved by | Decision ID |
|---|---|---|---|---|
| 2026-11-26 | Roles A, B and C assigned to Daniel Benfusi, Avishag Yonatan and Lior Karayev | Team confirmation of the provisional allocation | Lior (for the team) | D-24 |
| 2026-11-26 | GitHub accounts recorded: `XVortXx` (Daniel), `avishagyonatan-design` (Avishag), `Lior-Karayev` (Lior) | Confirmed by the project coordinator | Lior Karayev | D-24 (Q-01 resolved) |
| 2026-12-14 | Technology-layer ownership (A Flutter/UX, B backend/data, C integration/QA) replaced by feature ownership: Lior owns shared infrastructure, Home and navigation, P-F01 and P-F06; Daniel and Avishag together own P-F02–P-F05 (individual split open, Q-18) | Course-driven, project-wide move to feature-based development | Lior (in Paperclip, LIO-2); **Confirmed** (PR #3 merged by Lior, 14 Dec 2026); acknowledged in writing by Daniel and Avishag on issue #23 | D-39 |
| 2026-12-15 | Individual split of P-F02–P-F05 recorded: Daniel Benfusi owns P-F02 and P-F04; Avishag Yonatan owns P-F03 and P-F05; Lior keeps P-F01, P-F06 and shared infrastructure including the shared schema. Each feature owner implements their own feature and is responsible for its database migrations, coordinated with Lior. Resolves Q-18 | Lior stated that Daniel and Avishag confirmed (LIO-59, 15 Dec 2026); written confirmations on issue #23 (comments 7750756313, 7762805086) | Lior (in Paperclip, LIO-59); **Confirmed** | D-57 (refines D-39) |
| 2026-12-19 | Rate-limiting infrastructure for P-F04.5 (rate counters, limit checks, RATE_LIMITED summary store, trusted client-IP rule of D-68; also used by the P-F01.3 join-code limit) moved from Daniel to shared infrastructure (Lior), implemented by the laptop Database & Supabase Engineer (now the desktop Supabase Engineer, D-76). Daniel keeps P-F04 and owns the integration of rate limiting in the guest and gate flows (P-F04.5) | Spread Daniel's Must load (R-21); one limiter shared by P-F01 and P-F04 | Lior Karayev (issue #73) | Proposed amendment of D-57; Confirmed by Lior's merge of PR #41; DECISION_LOG row added in the post-merge docs follow-up (#99) after #35 and #40 merge, to avoid ID and text conflicts; acknowledgement pending (Daniel) |
