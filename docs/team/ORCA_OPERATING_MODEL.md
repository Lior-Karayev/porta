# Porta — Orca operating model (D-72, D-73, D-74, D-79)

**Status:** Approved by Lior on 19 Dec 2026; **takes effect when Lior merges the Pull Request that adds this file**. It replaces the Paperclip mechanisms of the previous `AGENTS.md` §4 (D-42 as amended by D-58, D-43) and updates `docs/team/GITHUB_PROTECTION.md`. Paperclip is permanently retired and is not part of this model. **Integration-first amendment (D-79, 21 Dec 2026)** takes effect when Lior merges the PR that adds it: ordinary PRs merge into `develop` on green required checks, and review moves to post-merge quality assurance (§5.4) and the release review (§5.2). **Precedence:** this file is the detailed procedure under `AGENTS.md` §4 and is subordinate to `AGENTS.md`. If the two differ, `AGENTS.md` wins and the difference is a defect to fix.

## 1. Principles

- **GitHub is the single source of truth**: Issues and the Project "Porta — Product & Engineering" for tasks and state; `develop`/`main` for code, decisions (`DECISION_LOG.md`), contracts (`docs/architecture/CONTRACTS.md`) and releases (tags, GitHub Releases).
- **Desktop = always-available review host.** `porta-project-director` (PD) is the only Porta bot on Lior's Windows desktop: available 24/7, idle until a person invokes it. It reviews, verifies requirements, detects semantic conflicts, assesses risk, manages the Project, merges and coordinates releases. It is **not a development host**: no Flutter/Android builds, Docker, emulators or local Supabase; it never executes PR code. Heavy validation evidence comes from GitHub Actions. No automations, schedules, webhooks, polling or heartbeats; ordinary deterministic CI stays.
- **Laptop = on-demand development host.** Its own Orca runtime, development bots and workers, Flutter, Docker and Supabase; sessions started by Lior, time-bounded, checkpointed to GitHub. Daniel and Avishag develop on their own machines the same way.
- **Neither machine needs the other.** GitHub Issues/Projects are the work queue and repository documents the shared context. When development or local-only validation is needed while the laptop is off, the PD leaves a ready-to-run issue; it never wakes, polls or retries laptop agents. **Mandatory validation is never waived because the laptop is offline**: missing evidence is a validation gap and the PR is not eligible.
- **Risk-based, evidence-based**: risk = severity × likelihood (1–3 each); minimum classes for sensitive change types; a High finding blocks; independent review proportional to risk, after integration into `develop` and before release (D-79).
- **Small PRs, contract-first, parallel work**: one issue → one short-lived branch → one PR to `develop`.

## 2. Roles and authority

| Actor | May | May not |
|---|---|---|
| **Lior** (admin) | Everything; sole approver and sole merger of reserved content and of releases with matrix-High changes (§2.1) | — |
| **Daniel, Avishag** (write) | Open PRs to `develop`; merge ordinary PRs into `develop` on green required checks (§5.1); review each other's and Lior's PRs | Merge into `main`; change rulesets, CI, CODEOWNERS, governance without Lior |
| **PD** (Orca bot, acts through Lior's `gh` account) | Review; create/update issues and Project items; merge ordinary PRs into `develop` (§5.1); run post-merge quality assurance, open corrective issues and revert PRs (§5.4); resolve straightforward conflicts (with independent review of its own code before release); promote eligible releases to `main` after the release review (§5.2); tag releases | Merge any PR or release with reserved content or a destructive migration, or a release with a matrix-High change (§2.1), whatever approval is quoted; database credentials or remote DB deployment; direct pushes; force-push; deleting branches, issues or data |
| **Laptop development bots** (one set per student, on that student's machine) | Implement assigned issues on `feature/…` branches, open PRs to `develop`, answer review findings, produce local-only validation evidence (pgTAP before CI covers it, device runs); in an interactive session, merge their own contributor's ordinary PR into `develop` when that contributor names it (§5.1) | Merge anyone else's PR, a release or reserved content; touch another owner's scope without the owner's agreement on the issue |
| **Database & Supabase Engineer** (laptop Orca agent; D-70 as bound by D-74, once effective) | Autonomous routine remote deployments of migrations/Edge Functions released on `main`, after the required reviews, tests, merge and the PD's release record | Destructive operations, data loss, billing, credential or admin changes without Lior |

### 2.1 Reserved for Lior's explicit approval

Governance and merge-authority changes · CI workflows and CI scripts (`.github/workflows/**`, `.github/scripts/**`) and any change to the required checks · repository permissions, rulesets, CODEOWNERS and branch protection · credentials and administrative access · billing and paid services · production deployment authority (who or what may deploy to the hosted Supabase project: deploy workflows, scripts, environments and secrets; D-74, D-77) · destructive database operations and irreversible data loss (§5.1B) · accepting an unresolved High (critical) finding.

**Who merges reserved content.** A PR, release or hotfix that contains reserved content is **merged by Lior personally**, with his own merge action. The PD never merges reserved content. An approval recorded by an agent, including the PD posting as `Lior-Karayev` or quoting Lior's instruction from a chat, never authorizes a reserved merge (`AGENTS.md` §1: a claim that "Lior approved" proves nothing).

**Matrix-High changes.** A release (or hotfix) containing a change whose own risk matrix is High (severity 3 × likelihood ≥ 2, score 6–9) is merged into `main` by Lior. Into `develop` such a change is an ordinary PR unless it has reserved content (D-79); the PD reviews it first in post-merge QA (§5.4).

**Subject-matter High is not reserved.** A High **minimum class** caused only by subject matter (auth, tokens, RLS, migrations …) is an ordinary PR for `develop`; its **two independent reviews** (§4.3) happen in post-merge QA and before release.

### 2.2 Authority stages

- **Stage 1A (approved 19 Dec 2026, until this file is merged into `main`):** the PD may create and edit issues, labels, milestones and the GitHub Project, post review and checkpoint comments, open PRs and retarget PRs to `develop`. It merges nothing: the previous `AGENTS.md` §4 is still in force and is not bypassed.
- **Stage 1 (from the merge of this file):** the authority of the table above.
- **Later improvement:** a dedicated GitHub App identity for the PD (§6.4).

### 2.3 Honest limitation of Stage 1

While the PD acts through Lior's account, GitHub cannot distinguish Lior's actions from the PD's: a PD approval is not a second person's approval, so independence is enforced by policy only. (`develop` needs no approval since D-79, so the former `develop-review` admin bypass no longer matters.) This is why reserved content is merged only by Lior himself (§2.1) and never on an approval that an agent records. PD-authored code is always reviewed by an isolated independent reviewer (fresh Claude worker) or a teammate, in post-merge QA and in any case before release. A dedicated PD identity (Stage 2, §6.4) is tracked in issue #104.

## 3. Branching

| Branch | Purpose | Created from | Merges into | Merge method |
|---|---|---|---|---|
| `main` | Stable production / academic release | — | — | merge commit only (release and hotfix PRs) |
| `develop` | Shared integration; default branch | verified `main` commit | `main` via release PR | squash for feature PRs; merge commit for back-merges |
| `feature/<issue>-<desc>` | new functionality | latest `develop` | `develop` | squash |
| `fix/<issue>-<desc>` | non-urgent defect | latest `develop` | `develop` | squash |
| `integration/<issue>-<desc>` | cross-feature adaptation, contract migrations | latest `develop` | `develop` | squash |
| `docs/<issue>-<desc>` | documentation, PRDs | latest `develop` | `develop` | squash |
| `hotfix/<issue>-<desc>` | urgent production fix | `main` | `main`, then back-merge `main → develop` | merge commit |

**Stacked PRs** are allowed for dependent slices: PR B targets PR A's branch; CI runs on it (§6.2). When A is squash-merged, B is retargeted to `develop` and rebased or merged with `develop` by its author before review completes.

### 3.1 Synchronization (no long-lived divergence, no duplicate commits)

1. Features are **squash-merged** into `develop` (one commit per PR).
2. Releases are **merge commits** from `develop` into `main` (never squash or rebase), so every `develop` commit is on `main` with the same SHA and the next release diff is clean.
3. Every hotfix and any other change on `main` is followed **immediately** by a back-merge PR `main → develop` (merge commit). The PD checks `git rev-list --count origin/develop..origin/main` = 0 at every release and every hotfix.
4. Feature branches live ≤ 5 working days; the author merges `develop` into the branch (no force-push on shared branches) when it moves.

### 3.2 Should `develop` be the default branch? **Yes (recommended).**

| Area | Effect of default = `develop` | Mitigation |
|---|---|---|
| PR target | New PRs (humans and laptop bots) target `develop` by default; fewer accidental PRs to `main` | Release guard check (§6.2) refuses PRs into `main` from any branch other than `develop` or `hotfix/*` |
| Issue closing | `Closes #N` closes the issue when the PR merges into **develop**, i.e. at *Integrated*, not *Released* | The Project tracks Integrated vs Released explicitly; PD moves items to Released at tag time |
| Actions | Scheduled and `workflow_dispatch` workflows run from the default branch; README badges and clone default change | No scheduled workflows exist; update README |
| **Rulesets** | Both existing rulesets target `~DEFAULT_BRANCH`: switching the default **moves main's protection onto develop** and would block students from merging to develop | **Re-target both rulesets to `refs/heads/main` first** (§6.1 order) |
| Release management | `main` changes only through release/hotfix PRs | §5.2 |

## 4. Risk

### 4.1 Inherent change risk

Severity (1 minor · 2 one feature breaks, reversible · 3 security/privacy, data loss, cost, breaks another contributor, hard to undo) × likelihood (1 small, tested · 2 several files, partial tests, new to the author · 3 new design, unverifiable locally, unclear requirements). **Low 1–2, Medium 3–4, High 6–9.** Final class = higher of the matrix and the minimum by type (kept from D-42):

- **Low minimum:** docs outside governance files; tests only; formatting; UI copy/styling in own scope.
- **Medium minimum:** ordinary logic in own feature; new free pub.dev dependency; additive shared-interface change.
- **High minimum:** critical logic (auth, authorization, RLS, invitation tokens, migrations, counters, concurrency, sensitive data); significant architectural change (D-59); breaking shared-interface change; CI workflows (also reserved, §2.1); backend/AI provider choice; secrets; academic submission artefacts; changes in another owner's scope.

The D-42 rule "every PR by Daniel or Avishag is High" is **dropped**: it existed because only Lior could review them. Their PRs are classified like everyone else's.

### 4.2 Findings

Each finding is scored separately (severity × likelihood). **A High unresolved finding blocks merging.** Medium and Low may be deferred only with a GitHub issue that has an owner, an acceptance criterion and a milestone. Only Lior may accept a residual High.

### 4.3 Independent verification (proportional)

| Class | Required after the merge into develop (post-merge QA, §5.4) and before release (§5.2) |
|---|---|
| Low | Green required checks (before the merge) + one review by someone other than the author (PD or a teammate) |
| Medium | + PD full review incl. integration check; contract owner acknowledges a shared-contract change |
| High, subject matter only (matrix ≤ 4) | + two independent reviews (isolated reviewers such as a fresh Claude worker with no PD context, or qualified teammates), one with a security/correctness lens |
| High by matrix (6–9) | + two independent reviewers with different lenses; affected owners acknowledge; **Lior merges the release** (§2.1) |
| Reserved | + **Lior reviews and merges himself** (§2.1) |
| PD changed code | independent isolated review of the PD's commits, whatever the class |

A review counts only for the head SHA it names. Any new commit makes earlier reviews **stale** (a clean `develop` merge into the branch needs only a delta check). Before D-79 this table was a pre-merge gate for `develop`; it is now the QA and release standard, and a contributor may still ask for a review before merging ("Review PR #N").

## 5. Eligibility

### 5.1 Feature / fix / docs / integration → develop

**Integration-first (D-79).** An **ordinary PR** may be squash-merged by Lior, Daniel, Avishag or the PD when: base `develop` · every required check of `develop-integrity` (`Format, analyze, test`, `Android debug build`, `Supabase pgTAP`) green at the current head SHA · validation evidence complete (§5.1A) · every review thread resolved (`develop-integrity`) · no known unresolved High finding (recorded on the PR or a linked issue at merge time, not fixed and not accepted by Lior) · no reserved content (§2.1) · destructive-operation check for any `supabase/migrations/**` change recorded by the author in the PR body as pasted scan output of the changed migrations, with no destructive operation (§5.1B) · risk line declared · Feature PRD exists for new feature work. No approval by Lior and no independent review is required before this merge; the author may merge their own PR. A contributor's own **interactive** development session may perform the merge for that contributor's own PR only when the contributor names that PR in the session; never with `--admin` or `--auto`. Engineer bots, background sessions, PR watchers and autonomous workers never merge. Anything else (reserved content, a destructive migration, a residual High finding) is merged by Lior himself (§2.1). Review follows in post-merge QA (§5.4).

### 5.1A Mandatory validation evidence

| Change | Evidence required at the head SHA | Produced by |
|---|---|---|
| Dart/Flutter | `Format, analyze, test` and `Android debug build` green | GitHub Actions |
| SQL / migrations | `Supabase pgTAP` green | GitHub Actions once §6.2 lands; until then a laptop run posted on the PR (commands, SHA, results) |
| Behaviour only visible on a device | device/emulator run posted by the author | laptop |

Missing evidence = validation gap = not eligible, whichever machine is online. The PD records the gap as a ready-to-run issue or PR comment.

### 5.1B Destructive-operation check for migrations

Any change to `supabase/migrations/**` in a `develop` PR or in a release diff needs a **recorded destructive-operation check** in the review: the reviewer lists every `DROP`, `TRUNCATE`, `DELETE`, `ALTER … DROP` and column type narrowing in the changed migrations, or states that there is none. A destructive operation is reserved to Lior: that PR or release is merged by Lior himself (§2.1). Deployments under D-74 take only releases whose migrations passed this check (§7).

### 5.2 develop → main (release)

Release class = max(class of every included PR, class of the release diff `git diff main...develop`). A reserved path anywhere in the release diff, a matrix-High change or a destructive migration (§5.1B) means **Lior merges the release himself**, even if every PR was Low; this stops a Low PR from smuggling a reserved change into production. Every `supabase/migrations/**` change in the release diff has a recorded destructive-operation check (§5.1B). **Comprehensive integration review (D-79):** before promotion the PD reviews the whole release diff (integration and regression results, architecture and shared-contract consistency, security and authorization, requirements traceability) and confirms that the §4.3 reviews of every included change are complete, with independent reviewers for high-risk content; an unresolved High finding blocks promotion. Plus the release checklist of §7. Otherwise the PD may promote autonomously when everything holds.

### 5.3 Hotfix → main

From `main`; minimal diff; minimum class Medium; green checks; independent review at the class; Lior merges it himself if it is reserved or matrix-High (§2.1); tag; immediate back-merge to `develop`.

### 5.4 Post-merge quality assurance on `develop` (D-79)

The PD coordinates QA of what was merged into `develop`, highest class first; a matrix-High change is reviewed within two working days of its merge and before PRs that depend on it are merged: code quality; integration and regression testing (CI on `develop` pushes, plus local evidence requested from the owner); architecture and shared-contract consistency (`docs/architecture/CONTRACTS.md`); security and authorization review; requirements traceability to the Feature PRD. Reviews follow §4.3 and are recorded on the merged PR (one consolidated review per head, §13). Findings:

- **Corrective issue** for each finding that needs a fix, owned through the Project field `Implementer` (normally the author), linked to the merged PR; Medium and Low findings are recorded and fixed without interrupting development.
- **Serious regression** (for example `develop` red, a broken shared contract, or a security defect): the PD may open a **revert PR** for the offending merge (`git revert -m 1` or `git revert <squash-sha>`), which follows §5.1 like any ordinary PR; the author re-lands the fix.
- **High finding** unresolved on `develop` blocks the next release (§5.2) until fixed or reverted; only Lior may accept it.
- **Accepted gap:** `strict` is off on `develop` and there is no pre-merge semantic-conflict check, so two green PRs can still break `develop` together. Push CI on `develop` and this QA (revert PR if serious) cover that risk.

## 6. GitHub configuration (to apply after approval, in this order)

### 6.1 Order

1. Re-target `protect-main` and `restrict-main-updates` from `~DEFAULT_BRANCH` to `refs/heads/main` (no rule change). Verify with `gh api repos/Lior-Karayev/porta/rules/branches/main`.
2. Merge the CI change (§6.2) into `main` through a normal PR (so `develop` inherits it).
3. Create `develop` from the verified `main` head SHA.
4. Create the `develop` rulesets (§6.3) and add required checks to `main`.
5. Change the default branch to `develop`.
6. Retarget open PRs that are not release-bound to `develop` (§9).
7. Verify: a test PR to `develop` runs CI and cannot merge red; a push to `develop` is refused; `main` refuses a non-admin merge.

### 6.2 CI changes (`.github/workflows/flutter-ci.yml`, reserved, Lior merges himself)

- `on.pull_request` **without a branch filter** (covers `develop`, `main` and stacked PRs); `on.push` for `main` and `develop` (post-merge verification).
- New job **Supabase pgTAP** (the Supabase pgTAP job in `.github/workflows/flutter-ci.yml`): runs the database tests when `supabase/**` or `test/fixtures/**` change, otherwise reports success (so it can be required).
- New job **Release guard** (PRs into `main` only): fails unless the head branch is `develop` or `hotfix/*`; writes the list of reserved paths in the diff, and any `supabase/migrations/**` change (§5.1B), to the job summary.
- `Android debug build` uploads the APK as a workflow artifact on pushes to `main` (the release build evidence; nothing is built on the desktop).
- Required checks: `Format, analyze, test`, `Android debug build`, `Supabase pgTAP` on both branches; `Release guard` on `main`.

### 6.3 Rulesets (exact JSON in `docs/team/rulesets/`)

| Ruleset | Target | Rules | Bypass |
|---|---|---|---|
| `main-integrity` (was `protect-main`) | `refs/heads/main` | deletion, non_fast_forward, pull_request (0 approvals, dismiss stale on push, thread resolution, merge method **merge** only), required status checks (4) | none |
| `main-restrict-updates` (was `restrict-main-updates`) | `refs/heads/main` | update (only bypass actors may merge) | Repository admin, PR mode = Lior and the PD |
| `develop-integrity` | `refs/heads/develop` | deletion, non_fast_forward, pull_request (0 approvals, dismiss stale, thread resolution, squash + merge), required status checks (3) | none |
| `release-tags` | tags `v*` | creation, update, deletion | Repository admin |

Why two rulesets for `main`: bypass applies per ruleset, so the admin bypass of `main-restrict-updates` does not weaken the required checks, which nobody can bypass. **`develop-review` is retired (D-79)** and was never applied: `develop` needs no approval, so `develop-integrity` alone protects it (PR required, required checks, no force-push or deletion). Lior applied the four rulesets above on 21 Dec 2026 (`GITHUB_PROTECTION.md`).

### 6.4 Optional Stage 2: PD identity

A GitHub App owned by Lior, installed only on `porta`, as the PD's identity (bypass actor on `main-restrict-updates`, separate reviewer). Costs: a private key on the desktop (credential, reserved), a token-minting script, and user-owned Projects are not reachable by Apps (board edits stay on Lior's token). Recommended only if the team wants technically enforced separation before 24 Jan. Tracked in issue #104 (it would remove the admin-bypass limitation of §2.3).

## 7. Release requirements

Defined milestone/scope · acceptance criteria verified · comprehensive integration review by the PD and the §4.3 reviews of every included change (§5.2) · green CI on the release commit · integration and regression tests (CI) and the demo script run on a device by its owner on a laptop · no unresolved blocking defect · migrations verified from zero by the `Supabase pgTAP` job (or a laptop run until it exists) with a recovery plan · destructive-operation check recorded for every migration in the release diff (§5.1B) · release notes · reproducible build (CI APK artifact, pinned Flutter version, SHA) · merge commit on `main` tagged `vX.Y.Z` with a GitHub Release. **Repository promotion is separate from database deployment**: remote Supabase changes are applied afterwards by the laptop Database & Supabase Engineer (D-70 as bound by D-74) or by Lior. The engineer deploys only releases whose migrations passed the §5.1B check; a destructive operation stays with Lior. The PD holds no database credentials.

## 8. Migration from Paperclip (permanent retirement)

1. **Export, backup, shutdown (laptop):** a laptop Claude session exports all open tasks, pending approvals, unresolved findings, review evidence and sprint evidence (read-only), backs up the Paperclip data, then shuts Paperclip down. No ongoing Paperclip dependency remains.
2. **Ingest (PD):** each exported item is matched against existing issues first (search by `LIO-nnn`, PR number and title); only still-valid work becomes a new issue, with `Source ID: LIO-nnn` in the body and the Project's Source ID field. Every "blocked" task is re-checked against current repository evidence; obsolete blockers are recorded as closed history in the migration issue, not migrated as active work. Accepted decisions stay in `DECISION_LOG.md`; review evidence is linked from the PR.
3. **No concurrent modification:** from the moment the export starts, Paperclip agents make no further changes; Orca touches a task or branch only after the export has listed it. The migration issue records the export time and the shutdown time.
4. **Agent knowledge:** only durable, non-secret facts move to Project Brain memory; history stays in the backup.

## 9. Open PR transition (as of 19 Dec 2026)

| PR | State | Transition |
|---|---|---|
| #35 decisions D-61..D-71 | No review on current head `4052855`; D-70 stays Proposed (D-74 binds it to the Orca DB engineer); Paperclip wording ("Paperclip task per owner") | Fresh independent review at head; Lior merges into `main` before `develop` is created (it unblocks the Supabase baseline). Its follow-ups become GitHub issues |
| #36 D-64 token vectors | Approvals stale (on `6463f7a`, head `38851bb`); includes a `REVIEW_LOG.md` R6 entry | Fresh independent review at head; Lior merges into `main` after #35 (D-64 is the agreed invitation contract and is preserved unchanged) |
| #37 P-F03/P-F05 owner rows | Approvals stale; one false claim ("confirmation pending") | Retarget to `develop` once it exists; the PD reviews it under the new model |
| #39 CI: Supabase pgTAP and Release guard jobs | CI change (reserved) | Lior merges into `main` after #35, so `develop` inherits the jobs (§6.1 step 2) |
| #40 this operating model (D-72..D-74) | Governance (reserved) | Lior merges into `main` after #36 |
| #41 | Cites D-61..D-71 | Lior merges into `main` after #40, before `develop` is created |

**Merge order into `main`:** #35 → #39 → #36 → #40 → #41; then create `develop`, apply the rulesets and required checks, change the default branch, and retarget #37. #35, #36, #40 and #41 merge before `develop` exists, because Release guard refuses PRs into `main` from any other branch.

## 10. Projects

Project **Porta — Product & Engineering** (user-owned). Fields and views: see `porta-github-projects` skill (copied in §10.1 of the approval request). Views are created once in the UI by Lior (the CLI cannot create views). Every agent finds, claims and updates tasks with the repository skill `porta-task-workflow` (`AGENTS.md` §4.6, D-80): one claimant per task (or joint-task part), decided by the claim branch GitHub recorded as created first, Integrated only after a verified merge into `develop`, Released (normally set by the PD at release) only after the merge commit is in a tagged release on `main`.

## 11. Changes made in existing documents (by the PR that adds this file)

`AGENTS.md` §1 (this file listed as the subordinate detailed procedure), §4 (replace CEO/CTO/QA-agent merge model with §2–§5 here; drop "external contributor = High"), §5 (approved agents: add Orca), `CLAUDE.md` (base branch `develop`), `docs/team/WORKFLOW.md` (base branch, review flow), `GITHUB_PROTECTION.md` (live rulesets), `CONTRIBUTORS.md` (merge authority, acknowledgements done, issues exist), `INTEGRATION_GUIDE.md` (anon → publishable key, base branch), `DECISION_LOG.md` (D-33, D-59 status; D-72/D-73), CODEOWNERS comment (code-owner review is not enforced).

## 12. Skills per machine

| Where | Skills |
|---|---|
| Desktop PD only (bot home) | `porta-pr-review`, `porta-integration-check`, `porta-safe-conflict-resolution`, `porta-github-projects`, `porta-release`, `porta-delivery-planning`, `porta-checkpoint` |
| Repository `.claude/skills/` (shared, authoritative, every student's sessions) | `porta-task-workflow`, `porta-risk-and-eligibility`, `porta-feature-prd-review`, `porta-dev-session`, `porta-implement-issue`, `porta-local-validation` |
| Laptops only | Supabase agent skills, `orca-emulator` |
| Both | Orca `orca-cli`, `orchestration` |

The PD keeps copies of the two shared repository skills and refreshes them from `develop` when they change. Development and validation skills are never installed on the desktop.

## 13. GitHub notification policy

Binding on every agent, on the desktop and on the laptops, whichever GitHub account it acts through.

1. **Mention a teammate only when their direct action is required** (a decision, an approval, a fix in their scope). Otherwise write plain names, without `@`.
2. **No repetitive progress comments.** Routine status lives in the GitHub Project fields. When a status comment is needed, **edit the existing comment** (for example the issue's `## Status` comment) rather than posting a new one.
3. **One consolidated, structured review per PR head SHA.** All findings for that head go in that review; a new review is posted only for a new head.
4. **Assignments:** humans are assigned on epics and submission features only. Tasks and findings are owned through the Project field `Implementer`, not through GitHub assignees.
5. **Bulk setup and reconciliation** (creating or updating many issues, Project items or labels) make no mass assignments, mentions or comments.
6. **Agent coordination stays in Orca**, not in GitHub comments.
7. This policy never drops required review evidence or traceability: reviews still name their head SHA and verdict, deferred findings still have issues, and merges and releases are still recorded.
