---
name: porta-risk-and-eligibility
description: Score Porta change risk and review findings (severity x likelihood, 1-3 each), apply minimum classes for sensitive changes, set independent-verification requirements and decide merge eligibility for feature->develop, develop->main and hotfix. Use in every PR review, release decision, or when asked "is #N eligible".
---

# Risk and eligibility (keeps D-42 matrix and D-58 subject-matter rule)

## A. Inherent change risk (before looking for bugs)

Score severity (1 minor, 2 one feature breaks / reversible, 3 security, privacy, data loss, cost, breaks another contributor, hard to undo) × likelihood (1 small and tested, 2 several files / partial tests / new to author, 3 new design / unverifiable locally / unclear requirements). Product: 1–2 Low, 3–4 Medium, 6–9 High.

Final class = higher of matrix and **minimum by type** (never lowered):

- **Low:** docs outside governance files, tests only, formatting, UI copy/styling in the author's own scope.
- **Medium:** ordinary logic in the author's own feature; a free pub.dev dependency; an additive shared-interface change.
- **High:** critical logic (auth, authorization, RLS, invitation tokens, migrations, counters, concurrency, sensitive data); significant architectural change (D-59 items 1–5); breaking shared-interface change; CI workflows; provider selection; secrets; academic submission artefacts; changes inside another owner's scope.
- `docs/reviews/REVIEW_LOG.md`: before Stage 1 a reserved category (old AGENTS.md §4.3A). In Stage 1 it is frozen history, because GitHub PR reviews and merges are the audit trail; a PR that adds entries is a governance-docs change (High, not reserved).
- **Reserved (Lior):** governance and merge authority (AGENTS.md, CLAUDE.md, `docs/team/*`, decision status changes), CI workflows and scripts (`.github/workflows/**`, `.github/scripts/**`) and required checks, rulesets, CODEOWNERS, repository permissions, credentials/admin access, billing or paid services, destructive DB operations, irreversible data loss. Reserved content is merged only by Lior personally; the PD never merges it, and an approval recorded by an agent never counts.

Write the line in the review: `Risk: severity S × likelihood L = P → matrix X; minimum Y (reason); class Z; reserved: none|<what>`.

## B. Findings (separately)

Each finding: severity × likelihood → Low/Medium/High, never below what the reviewer gave without evidence.
- **High unresolved → blocks merge.** Only Lior may accept a residual High (reserved).
- **Medium/Low** may be deferred only with a GitHub issue that has owner, acceptance criterion and milestone; link it in the review.

## C. Independent verification (proportional)

| Class | Required before merge to develop |
|---|---|
| Low | Green required checks; PD review (or any teammate who is not the author) |
| Medium | Green checks; PD full review incl. integration check; contract owner's ack if a shared contract changes |
| High, subject-matter only (matrix ≤ 4) | Medium + **two** independent reviews (isolated fresh Claude workers or qualified teammates who are not the author), one with a security/correctness lens; then the PD may merge into develop |
| High by matrix (6–9) | Medium + **two** independent reviewers with different lenses; affected owners ack; **Lior merges** |
| Reserved | Lior reviews and merges himself |
| PD changed code | Independent isolated review of PD's change, whatever the class |

## D. Eligibility

**Authority stage first.** Until the governance PR adding `docs/team/ORCA_OPERATING_MODEL.md` is merged into `main` (Stage 1A), the previous `AGENTS.md` §4 is in force: nobody but Lior merges, and every PR by Daniel or Avishag (or their bots) is Lior-only; report "eligible under the new model: yes/no" separately. From that merge on (Stage 1), the rules below apply.

**Author identity.** Laptop bots of all three students push through their humans' accounts, and Lior's bots through `Lior-Karayev`. Take the accountable author from the PR body's declared author or the linked issue's Project field `Implementer` : `Laptop bot (X)` means human X is accountable; `Project Director` means a PD-changed PR, which needs an isolated independent review (table C); if the field is empty, fall back to the parent feature's assignee (a PD convention, not stated in §13.4), not from the account alone. An undeclared author on a shared account is a Low finding: "declare the author".

**Mandatory validation evidence** (never waived, whichever machine is online): Dart/Flutter change → `Format, analyze, test` + `Android debug build` green at head; SQL/migration change → `Supabase pgTAP` green at head (until that job exists: a laptop run posted on the PR with commands, SHA and results); behaviour only observable on a device → a device run posted by the author. Missing evidence = validation gap = not eligible.

**Feature/fix/docs/integration → develop** (PD may merge when all true): base is `develop`; head SHA reviewed = current head; required checks green at that SHA; no validation gap; no unresolved High finding; deferred findings tracked (B); verification of C met; no reserved content and no matrix-High change (Lior merges those himself); destructive-operation check recorded for any `supabase/migrations/**` change (DROP, TRUNCATE, DELETE, ALTER … DROP, column type narrowing; a positive result goes to Lior); no open semantic conflict with develop; author is not blocked by a dependency that is not yet on develop; the Feature PRD exists for new feature work.

**develop → main** (release PR, see `porta-release`): class = highest class of every PR included **and** of the release diff itself (`git diff main...develop --stat`, scan reserved paths). Any reserved path, matrix-High change or destructive migration in the release diff means Lior merges the release himself, even if each PR was Low; every migration in the diff has a recorded destructive-operation check. All included PRs merged eligibly; release criteria met.

**Hotfix → main**: branch `hotfix/<issue>-<desc>` from `main`; minimal diff; green checks; independent review at the hotfix's class (minimum Medium); Lior merges it himself if reserved or matrix-High; back-merge `main` → `develop` immediately after.

Output: `Eligible for develop: yes|no (reasons)`, `Eligible for main: yes|no|n/a (reasons)`, missing items with owners.
