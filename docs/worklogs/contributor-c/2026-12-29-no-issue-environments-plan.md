### 2026-12-29 · Hosted environment rules, README in two parts (revised 31 Dec 2026)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027) |
| Human contributor | Lior (C) |
| AI agent used | Claude Code workers, on behalf of porta-project-director (one for the first version, one for the revision, one for the review fixes) · reviewing: a separate read-only Claude Code worker, at `1359748` |
| GitHub Issue | none |
| Work completed | 29 Dec: a plan with a separate hosted DEV project; `README.md` split into a user part (released version only) and a developer part. 31 Dec: `docs/operations/ENVIRONMENTS.md` rewritten for one shared hosted project, with testing, migration, backup and release rules; README developer part and D-89 changed to match. Then the review findings PR308-F1 to F10 fixed, with a note added to SB-01 |
| Decisions | D-89 (Lior's words of 31 Dec and the parts of 29 Dec that stay; Proposed until his merge). Open questions are in section 11 of the document |
| Problems encountered | Written plans reset or delete hosted data (NFR plan §4.4 and §4.5, AC-INF1.10). Five integration tests do not refuse a hosted address. No record of the manual backup before a demo. The draft PRD of P-F02.4 (#319) accepts breaking `v0.4.1` |
| Tests performed | documentation only: statements read against the repository, links and anchors checked by script. No build, no hosted access |
| Commits / PR | #308 |

**31 Dec, after PR #328 merged** (Claude Code worker, Sonnet 5.6): merged `develop` into the branch. In the decision log D-89 and D-90 are both kept whole; the next free ID is D-91. Fixed R2, R3 and R4 of #329 in `ENVIRONMENTS.md` (migration table, hosted AI kill-switch demonstration, protective-limit exception); the rest of #329 stays open. #328 contradicts nothing in this PR's files. Documentation only; no build, test or database command.
