# Porta

Scheduled, controlled guest access to (simulated) community gates. A Flutter/Dart course project, Kinneret College, 2026–27.

**Current checkpoint: CP1 — application development** (D-40, from 14 Dec 2026). CP0 (PRD and planning documentation) is closed. Flutter development has started within Lior's scope (shared infrastructure, Home and navigation, P-F01, P-F06). Flutter work on P-F02–P-F05 starts when Daniel and Avishag pick up their features (D-39, Q-18).

**AI agents:** read [`AGENTS.md`](AGENTS.md) before doing anything. Claude Code loads it through [`CLAUDE.md`](CLAUDE.md).

## Scope (PRD v2.2)

Six major feature groups. Details are in PRD §7.

| ID | Feature group |
|---|---|
| P-F01 | Authentication and user management |
| P-F02 | Permission management |
| P-F03 | Guest invitations and sharing |
| P-F04 | Guest access and simulated gate |
| P-F05 | Activity history and notifications |
| P-F06 | AI-assisted permission creation |

Milestones: **M0** PRD submission 28 Nov 2026 · **M1** first MVP 12 Dec 2026 · **M2** Porta v1.0 30 Jan 2027 (proposed). Work runs in 14-day sprints.

## Repository map

| Path | Contents |
|---|---|
| `AGENTS.md` | Mandatory rules for every AI agent (single source) |
| `CLAUDE.md` | Claude Code entry point; imports `AGENTS.md` |
| `docs/prd/Porta-PRD.pdf` | Submission-ready Master PRD (single PDF) |
| `docs/prd/src/*.html` | PRD source, in parts (diagrams in Mermaid, wireframes in HTML/CSS) |
| `docs/prd/build.sh` | Rebuilds the PDF (needs Google Chrome; loads Mermaid from jsDelivr) |
| `docs/CP0_CHECKLIST.md` | Assignment requirements → PRD coverage (CP0, closed) |
| `docs/team/` | Contributor registry, workflow, GitHub protection guide |
| `docs/decisions/DECISION_LOG.md` | Confirmed / proposed / open decisions |
| `docs/features/` | Feature PRDs (15-section template, D-41; one per feature before it is built) |
| `docs/sprints/` | Sprint plan, sprint report template, carryover log |
| `docs/worklogs/` | One work log per contributor |
| `docs/reviews/` | Review log and detailed review findings |
| `docs/testing/` | Test reports |
| `docs/learning/` | Code Concepts Index |

## How work is merged

Every change goes through a Pull Request to `main` and declares a risk tier (Low, Medium, High). Agents open PRs and stop at `READY_FOR_HUMAN_REVIEW`. **Lior merges every High-risk PR himself, and every PR by a human contributor other than Lior (Daniel, Avishag, any future team member, and PRs from their agents or tools), at any tier.** Low- and Medium-risk PRs by Lior or by Lior Co.'s agents may also be merged by the designated merge agent after the required reviews and checks, **except a PR the merge agent authored itself (or pushed a commit to), which Lior merges at any tier**. No other agent merges (`AGENTS.md` §4, D-42).
