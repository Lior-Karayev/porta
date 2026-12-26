---
name: porta-risk-and-eligibility
description: Score Porta change risk and review findings (severity x likelihood, 1-5 each), apply minimum classes for sensitive changes, set independent-verification requirements for post-merge QA and release, and decide merge eligibility for feature->develop (integration-first, D-79), develop->main and hotfix. Use in every PR review, post-merge QA, release decision, or when asked "is #N eligible".
---

# Risk and eligibility (1–5 scale and automatic merge, D-87; integration-first merge model, D-79)

## A. Inherent change risk (before looking for bugs)

Score severity (1–5) × likelihood (1–5) with the steps of `docs/team/ORCA_OPERATING_MODEL.md` §4.1. Product: 1–4 Low, 5–14 Medium, 15–19 High, 20–25 Critical. Where a rule says "High", it includes Critical. Likelihood 3 or more needs a concrete, realistic scenario.

Final class = higher of matrix and **minimum by type** (never lowered):

- **Low:** docs outside governance files, tests only, formatting, UI copy/styling in the author's own scope.
- **Medium:** ordinary logic in the author's own feature; a free pub.dev dependency; an additive shared-interface change.
- **High:** critical logic (auth, authorization, RLS, invitation tokens, migrations, counters, concurrency, sensitive data); significant architectural change (D-59 items 1–5); breaking shared-interface change; CI workflows; provider selection; secrets; academic submission artefacts; changes inside another owner's scope.
- `docs/reviews/REVIEW_LOG.md`: before Stage 1 a reserved category (old AGENTS.md §4.3A). In Stage 1 it is frozen history, because GitHub PR reviews and merges are the audit trail; a PR that adds entries is a governance-docs change (High, not reserved).
- **Reserved (Lior):** governance and merge authority (AGENTS.md, CLAUDE.md, `docs/team/*`, decision status changes), CI workflows and scripts (`.github/workflows/**`, `.github/scripts/**`) and required checks, rulesets, CODEOWNERS, repository permissions, credentials/admin access, billing or paid services, production deployment authority (who or what may deploy to the hosted Supabase project: deploy workflows, scripts, environments and secrets; D-74, D-77), destructive DB operations, irreversible data loss. Reserved content is merged by Lior or, under D-86, by the PD (no High score, no destructive migration, independent review recorded at the head first; `AGENTS.md` §4.2). A change to the deploy or setup workflows or their scripts, or to who or what may deploy or write to the hosted project, also needs Lior's explicit approval before the merge, given to the PD directly or by merging it himself (D-77, `AGENTS.md` §4.4). The reserved actions themselves stay Lior's (`AGENTS.md` §4.4).
- **High score (D-86)** = matrix 15–25 (D-87), and a High class from the minimum by type alone is not a High score. For reserved content, releases and hotfixes, the independent review states its own severity × likelihood, and the higher score counts. Into `develop`, an ordinary PR is judged by its findings, not by the score of the change (D-87). The PD merges no release, hotfix or reserved content with a High score, nothing with a destructive migration or an unresolved High finding, and never a PR that widens its own authority: Lior does.

Write the line in the review: `Risk: severity S × likelihood L = P → matrix X; minimum Y (reason); class Z; reserved: none|<what>`.

## B. Findings (separately)

Each finding: severity × likelihood on the same scale, scored by the reviewer, never lowered without evidence.
- **High or Critical unresolved (15 or more) → blocks merge.** Two fix rounds and a review round, then one more cycle with a different approach, then park the PR and give Lior the options (`AGENTS.md` §4.3). Only Lior may accept a residual High (reserved).
- **Medium/Low** may be deferred only with a GitHub issue that has owner, acceptance criterion and milestone; link it in the review. On Daniel's and Avishag's work, add the fix request to their next task: its issue counts, and the merge does not wait (`AGENTS.md` §4.3, D-86).

## C. Independent verification (proportional)

| Class | Required after the merge into develop (post-merge QA) and before release |
|---|---|
| Low | Green required checks; PD review (or any teammate who is not the author) |
| Medium | Green checks; PD full review incl. integration check; contract owner's ack if a shared contract changes |
| High, subject-matter only (score below 15) | Medium + **two** independent reviews (isolated fresh Claude workers or qualified teammates who are not the author), one with a security/correctness lens |
| High or Critical by matrix (15–25) | Medium + **two** independent reviewers with different lenses; affected owners ack; **Lior merges the release** |
| Reserved | The reviews of its class, at least one independent, at the head **before** the merge; then Lior or the PD merges (D-86) |
| PD changed code | Independent isolated review of PD's change, whatever the class |

Since D-79 this table is not a gate for merging into `develop`, except for reserved content and for sensitive changes, whose two independent reviews are recorded before the merge (D-87, `docs/team/WORKFLOW.md` §5.2). Review merged PRs highest class first; open a corrective issue (owner via the Project field `Implementer`) per finding that needs a fix; open a revert PR for a serious regression on `develop` (`ORCA_OPERATING_MODEL.md` §5.4).

## D. Eligibility

**Authority stage first.** The integration-first rules below apply from Lior's merge of the PR that adds D-79. Before that merge, the D-72 rules apply (pre-merge independent verification of C, matrix-High merged by Lior); report "eligible under D-79: yes/no" separately.

**Author identity.** Laptop bots of all three students push through their humans' accounts, and Lior's bots through `Lior-Karayev`. Take the accountable author from the PR body's declared author or the linked issue's Project field `Implementer` (`porta-task-workflow`), not from the GitHub assignee or the account alone. A `Desktop FE (Lior)` or `Desktop SE (Lior)` value makes Lior accountable, an old `Laptop bot (X)` value makes X accountable, and `Project Director` marks code changed by the PD, which needs the independent review of `AGENTS.md` §4.3. An undeclared author on a shared account is a Low finding: "declare the author".

**Mandatory validation evidence** (never waived, whichever machine is online): Dart/Flutter change → `Format, analyze, test` + `Android debug build` green at head; SQL/migration change → `Supabase pgTAP` green at head (until that job exists: a laptop run posted on the PR with commands, SHA and results); behaviour only observable on a device → a device run posted by the author. Missing evidence = validation gap = not eligible.

**Feature/fix/docs/integration → develop** (ordinary PR; Lior, Daniel, Avishag or the PD, or the contributor's own interactive session when that contributor names the PR, may squash-merge when all true; engineer bots, watchers and background sessions never merge): base is `develop`; every required check (`Format, analyze, test`, `Android debug build`, `Supabase pgTAP`) green at the current head SHA; no validation gap; every review thread resolved; no known unresolved High finding (recorded on the PR or a linked issue at merge time, not fixed and not accepted by Lior); no reserved content (Lior merges that, or the PD under D-86); once Lior has made them required, `Gemini review` and `Independent reviews` green at the head (D-87; no review is never green); destructive-operation check recorded in the PR body as pasted scan output for any `supabase/migrations/**` change (DROP, TRUNCATE, DELETE, ALTER … DROP, column type narrowing; a positive result goes to Lior); risk line declared; the Feature PRD exists for new feature work. No approval is needed before this merge; C follows in post-merge QA. Auto-merge only as `AGENTS.md` §4.2 allows.

**Release → main** (a selective `release/v*` branch with only the submission features due that week, or `develop` when everything on it may be released; D-86, `ORCA_OPERATING_MODEL.md` §5.2; see `porta-release`): comprehensive integration review by the PD; every included PR has the verification of C at its merged head (independent reviewers for high-risk content); no unresolved High finding on `develop`. Class = highest class of every PR included **and** of the release diff itself (`git diff main...<release head> --stat`, scan reserved paths). A matrix-High change or destructive migration in the release diff means Lior merges the release himself; a reserved path makes the release reserved content, even if each PR was Low. The release's migrations are a prefix of `develop`'s list; every migration in the diff has a recorded destructive-operation check. All included PRs merged eligibly; release criteria met (`ORCA_OPERATING_MODEL.md` §7).

**Hotfix → main**: branch `hotfix/<issue>-<desc>` from `main`; minimal diff; green checks; independent review at the hotfix's class (minimum Medium); Lior merges it himself if matrix-High or destructive, otherwise Lior or the PD (D-86); back-merge `main` → `develop` immediately after.

Output: `Eligible for develop: yes|no (reasons)`, `Eligible for main: yes|no|n/a (reasons)`, missing items with owners.
