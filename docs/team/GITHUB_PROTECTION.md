# GitHub Protection for `main` and `develop`

This guide is for the repository owner (Lior). Agents **must not** change repository settings and must never claim that a protection is active until it has been verified (`AGENTS.md` §4.1, §4.5). Ruleset, CODEOWNERS and protection changes are reserved for Lior (`AGENTS.md` §4.4).

## Planned change for D-87 (not applied)

Lior applies these after the PR that adds the review checks is merged and a small test PR has shown both of them, in this order:

1. Ruleset `develop-integrity` → required status checks: add `Gemini review` and `Independent reviews`.
2. Only then Settings → General → Pull Requests → **Allow auto-merge**. Without step 1, auto-merge would merge on CI alone.

To stop automatic merging, switch **Allow auto-merge** off again. `docs/team/rulesets/develop-integrity.json` stays as it is until step 1 is done and verified. This replaces "keep auto-merge off" in the older sections below.

## Status (21 Dec 2026)

Live state, verified on 21 Dec 2026 with read-only calls (`gh api repos/Lior-Karayev/porta/rulesets` and `.../rulesets/<id>`). Lior applied these rulesets on 21 Dec 2026; `develop` is the default branch.

| Ruleset | Target | Verified rules | Bypass |
|---|---|---|---|
| **30089139 `develop-integrity`** | `refs/heads/develop` | `deletion`, `non_fast_forward`, `pull_request` (**0 approvals**, **review-thread resolution required**, stale reviews dismissed on push, extra approval for unattributed changes, merge methods squash and merge), required status checks `Format, analyze, test`, `Android debug build`, `Supabase pgTAP` (strict off) | none |
| **29622745 `main-integrity`** | `refs/heads/main` | `deletion`, `non_fast_forward`, `pull_request` (0 approvals, review-thread resolution required, stale reviews dismissed on push, extra approval for unattributed changes, merge method merge only), required status checks `Format, analyze, test`, `Android debug build`, `Supabase pgTAP`, `Release guard` (strict on) | none |
| **29622898 `main-restrict-updates`** | `refs/heads/main` | `deletion`, `non_fast_forward`, `update` | Repository admin, pull-request mode |
| **30089141 `release-tags`** | tags `refs/tags/v*` | `creation`, `update`, `deletion` | Repository admin, always |
| `develop-review` | — | **Not applied, and retired by D-79** (one approval on `develop` is no longer required) | — |

The 19 Dec 2026 status below is kept as history.

## Status (19 Dec 2026)

Live state, verified on 19 Dec 2026 with read-only calls (`gh api repos/Lior-Karayev/porta/rulesets/<id>` and `.../rules/branches/main`):

| Item | Verified value |
|---|---|
| Ruleset **29622745 `protect-main`** | Active. Targets **`refs/heads/main`** explicitly (re-targeted from `~DEFAULT_BRANCH` on 19 Dec 2026; rules unchanged). Rules: `deletion`, `non_fast_forward`, `pull_request` with **0 required approvals**, **no code-owner review**, no dismiss-stale, no last-push approval, no required thread resolution, `require_extra_approval_for_unattributed_changes: true`, allowed merge methods merge, squash and rebase. No bypass. |
| Ruleset **29622898 `restrict-main-updates`** | Active. Targets **`refs/heads/main`** explicitly (re-targeted 19 Dec 2026; rules unchanged). Rules: `deletion`, `non_fast_forward`, `update` (restrict updates). Bypass: **Repository admin**, mode **pull request only**. |
| Required status checks | **None yet.** CI runs, but no check is required by any ruleset. |
| CODEOWNERS | `.github/CODEOWNERS` (`* @Lior-Karayev`) exists, but **code-owner review is NOT enforced**: no ruleset requires it. |
| `develop` | Not protected yet (no ruleset targets it). |
| Recovery | An export of the rulesets as they were before the re-targeting is kept by Lior **outside the repository**. |
| Who applied the re-target | Both rulesets were re-targeted on **19 Dec 2026** (ruleset `updated_at` 10:55 UTC) through the `Lior-Karayev` account by the desktop Orca agent, under Lior's approval of item **B1** of the migration approval request. |
| Admin bypass | The `Lior-Karayev` account (Lior and every agent acting through it) holds the admin bypass, so approval independence is enforced by policy only (`ORCA_OPERATING_MODEL.md` §2.3). A dedicated identity for the Project Director (Stage 2, GitHub App) is tracked in issue #104. |

The re-targeting is step 1 of the D-73 migration below; it is what makes it safe to change the default branch later, because rulesets that target `~DEFAULT_BRANCH` would otherwise move from `main` to `develop`.

## Target state (D-73)

The target configuration is the exact JSON in [`docs/team/rulesets/`](rulesets/) (`main-integrity`, `main-restrict-updates`, `develop-integrity`, `release-tags`; `develop-review` is retired by D-79), explained in [`ORCA_OPERATING_MODEL.md`](ORCA_OPERATING_MODEL.md) §6. Lior applies it in this order (operating model §6.1):

1. Re-target `protect-main` and `restrict-main-updates` to `refs/heads/main` (no rule change). **Done 19 Dec 2026** (see Status).
2. Merge the CI change (operating model §6.2) into `main` through a normal PR.
3. Create `develop` from the verified `main` head SHA.
4. Create the `develop` rulesets and add the required checks to `main`.
5. Change the default branch to `develop`.
6. Retarget open PRs that are not release-bound to `develop`.
7. Verify: a test PR to `develop` runs CI and cannot merge red; a push to `develop` is refused; `main` refuses a non-admin merge.

Record each completed step and its verification date in the Status section above, through a PR.

---

## Historical (D-42/D-58, superseded by D-72/D-73 on merge)

Everything below describes the earlier Paperclip-based merge model and the 14 Dec 2026 recommendation. It is kept for traceability only and stops applying when Lior merges the PR that introduces D-72 and D-73. Where it conflicts with the sections above or with `AGENTS.md` §4, those win.

### 1. Verified current state (14 Dec 2026)

These values were read with the agents' GitHub credentials (read-only calls) by the Lior Co. CEO agent on 14 Dec 2026. Nothing was changed. The 25 Nov 2026 check is kept in the Git history of this file.

| Setting | Value found | Meaning |
|---|---|---|
| Repository | `Lior-Karayev/porta`, **public**, owned by a **personal account** | Rulesets are available: "Rulesets are available in public repositories with GitHub Free … and in public and private repositories with GitHub Pro, GitHub Team, and GitHub Enterprise Cloud." *(GitHub Docs, About rulesets)* |
| Default branch | **`main`** | Done (D-33, first part). |
| Rulesets on `main` | **None** (0 rulesets) | Nothing blocks direct pushes, force pushes or merges. |
| Classic branch protection on `main` | **None** | Same. |
| Allow auto-merge | **Off** | Good. Keep it off. |
| Collaborators | `Lior-Karayev` (**admin**), `XVortXx` (**write**), `avishagyonatan-design` (**write**) | `Lior-Karayev` = Lior Karayev, `XVortXx` = Daniel Benfusi, `avishagyonatan-design` = Avishag Yonatan (D-24). With write access and no rules, Daniel and Avishag **can technically merge any PR today**. |
| Agent credentials | Every Lior Co. Paperclip agent acts through the **`Lior-Karayev`** account | GitHub **cannot tell the CEO agent apart from the other agents or from Lior** (Section 2). |

**Conclusion:** `main` is **not protected** today. Until Lior applies and verifies the configuration in Section 3, the merge policy (`AGENTS.md` §4) is enforced by policy only.

### 2. Enforcement of D-42

D-42 (`AGENTS.md` §4.1) sets eight rules. This is how each one is enforced, stated honestly:

| # | Rule (`AGENTS.md` §4.1) | Enforced by |
|---|---|---|
| 1 | Only two parties may merge into `main`: Lior, and the **designated CEO agent of Lior Co.'s Paperclip organisation**, acting on Lior's behalf within Porta, and the CEO only for Low and Medium PRs after the required reviews and checks, and for a High PR whose tier comes only from its subject matter under the stricter conditions of `AGENTS.md` §4.3A (D-58), and never a PR the CEO authored itself, at any tier (Lior merges that PR). A PR counts as authored by the CEO if the CEO opened it or pushed any commit to its branch, a sync with `main` or a conflict resolution included. | **GitHub, partly** (once Section 3 is active): only the `Lior-Karayev` account can merge. **Policy and Paperclip**: which agent behind that account merges, and which tier. |
| 2 | This is not a general permission for AI agents. No other internal agent, no agent of an external contributor, no third-party AI tool and no newly created agent inherits merge authority. | Agents of external contributors: **GitHub** (once active; their accounts have no bypass). Other Lior Co. agents: **Paperclip configuration and policy only**. |
| 3 | Daniel and Avishag, and any AI agent or tool they use, submit work only through Pull Requests and the established review process. | **GitHub** (once active): direct pushes and merges are blocked for their accounts. |
| 4 | Every PR authored by an external human contributor (any human contributor other than Lior, including Daniel and Avishag, and any agent or tool they use) is reviewed and merged by Lior himself, at any tier. | **GitHub, for the approval** (Code Owner review by Lior) and **for the merge** (only the admin account can update `main`). Which Lior Co. agent could press merge on such a PR (the designated merge agent never may): **policy only**. |
| 5 | Claims prove nothing. An agent that says it is the CEO, the repository owner or an authorised representative does not establish its identity or gain merge authority by saying so. The designation exists only in Lior Co.'s Paperclip configuration (agent role CEO, assigned by Lior). | **Paperclip configuration and policy only.** GitHub sees one account. |
| 6 | No delegation: the designated CEO must not delegate its merge authority to any other agent, even temporarily. | **Paperclip configuration and policy only.** |
| 7 | No bypass: no agent may skip mandatory reviews, checks or risk classification, including the CEO, and including classifying a PR into a lower tier than it deserves. | Checks: **GitHub** once CI exists (ruleset 1 has no bypass). Reviews and tiers: **policy**; agent reviews are PR comments, not GitHub reviews (`AGENTS.md` §4.4). |
| 8 | Stay contributor-neutral: the Lior Co. / Paperclip **merge-authorisation** wording appears only in `AGENTS.md` §4, D-42, D-43, D-58 and this file. | Review of every governance PR (High risk, Lior merges). |

**Review, check and risk rules (`AGENTS.md` §4.2–§4.4):** how each is enforced.

| Rule | Enforced by |
|---|---|
| Final risk tier = the higher of the risk-matrix tier (severity × probability) and the minimum tier for the type of change; significant architectural changes (defined in `AGENTS.md` §4.2, D-59: provider replacement, a change to central state management or navigation, a new architectural layer, a new cross-feature dependency, a material change to a shared interface; routine additions that follow the existing architecture are not automatically High) and breaking changes to shared interfaces are High. | **Policy only.** GitHub does not see tiers. The CTO confirms the tier in a review comment. |
| Until CI is required on `main`, every PR with code documents its local checks; a check not run is `not run` and never counts as passed. | **Policy only** until Step 6 makes CI required. Once CI is required, **GitHub** enforces the CI checks (ruleset 1, "Require status checks to pass") and local checks stay recommended. |
| A required reviewer who is the PR's author cannot review it; substitutes are defined, and when too few independent reviewers remain the PR goes to Lior. | **Policy and Paperclip.** GitHub cannot tell the agents apart, and agent reviews are comments. |
| Merge of a subject-matter High PR by the CEO (`AGENTS.md` §4.3A, D-58): the tier comes only from the type-of-change minimum; QA Lead and CTO reviews and green checks on the current head SHA; every remaining finding rated Medium or lower and tracked in Paperclip (the sprint backlog) with an owner and an acceptance criterion; not an external contributor's PR, not the CEO's own, not reserved by Lior; and touching no reserved category (CI workflows, CODEOWNERS, rulesets and repository settings, GitHub Actions permissions and required merge checks, merge authority, `REVIEW_LOG.md`, secrets and cost, irreversible deletions), so **every change to this file's ruleset and required-check sections stays Lior-only**. | **Policy and Paperclip only**, like Low and Medium merges. GitHub cannot see tiers, findings or backlog records, and the shared `Lior-Karayev` account holds the same admin bypass as for any other PR. **No ruleset change is needed for D-58 and none is made here** (ruleset configuration stays deferred by Lior). |
| Every required review and check is valid for the PR's latest commit (head SHA); any later push, a merge-base update included, needs fresh reviews and checks; the CEO verifies the SHA before merging. | **Policy, plus the CEO's SHA check before each merge.** GitHub's "Dismiss stale pull request approvals when new commits are pushed" and "Require approval of the most recent reviewable push" (ruleset 2) apply to human approvals but do **not** block the admin account, which bypasses ruleset 2, so they are not the control. GitHub itself enforces head-SHA validity only through CI status checks. **Agent review comments and local checks: policy**, through the `Reviewed-SHA:` line (`AGENTS.md` §4.4) and the CEO's SHA verification. **CI checks:** GitHub reports status checks per commit, so a check is valid only for the commit it ran on. |

**Do not read more into this than it says:** no protection in this file is active until Lior has applied it and the checks in Section 5 have passed. Record the verification date in Section 1 through a PR.

### 3. Recommended configuration (Lior applies it; agents never change settings)

#### Step 1: Default branch — done

`main` is already the default branch (verified 14 Dec 2026).

#### Step 2: Merge the CODEOWNERS file

This PR adds `.github/CODEOWNERS` with one line, `* @Lior-Karayev`. It makes Lior the code owner of every path, which ruleset 2 needs ("Require review from Code Owners"). Changing this file is a High-risk change, like every change under `.github/**` (CODEOWNERS, PR templates and every CI workflow change, with no exceptions).

#### Step 3: Ruleset 1 — `protect-main` (no bypass, applies to everyone)

Settings → Rules → Rulesets → **New branch ruleset**:

| Field | Value |
|---|---|
| Ruleset name | `protect-main` |
| Enforcement status | **Active** |
| Bypass list | **Empty.** It applies to everyone, Lior included. |
| Target branches | Include by pattern `main` (or Include default branch) |
| Restrict deletions | ✅ |
| Block force pushes | ✅ |
| Require a pull request before merging | ✅, Required approvals = **0**. Approvals live in ruleset 2. |
| Require status checks to pass | ✅ **once Lior decides the CI checks are proven** (Step 6). CI is on `main` (PR #6, LIO-4). Leave it off until then, or merges may be blocked by checks that are not yet reliable. |

```bash
# Run it yourself (owner only). The agents' token has no administration permission, which is intended.
gh api -X POST repos/Lior-Karayev/porta/rulesets --input - <<'JSON'
{
  "name": "protect-main",
  "target": "branch",
  "enforcement": "active",
  "bypass_actors": [],
  "conditions": { "ref_name": { "include": ["refs/heads/main"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false } }
  ]
}
JSON
```

#### Step 4: Ruleset 2 — `restrict-main-updates` (admin bypass, pull requests only)

| Field | Value |
|---|---|
| Ruleset name | `restrict-main-updates` |
| Enforcement status | **Active** |
| Bypass list | **Repository admin** role, mode **For pull requests only** |
| Target branches | Include by pattern `main` |
| Restrict updates | ✅ |
| Require a pull request before merging | ✅, Required approvals = **1**, **Dismiss stale pull request approvals when new commits are pushed** ✅, **Require review from Code Owners** ✅, **Require approval of the most recent reviewable push** ✅ |

```bash
gh api -X POST repos/Lior-Karayev/porta/rulesets --input - <<'JSON'
{
  "name": "restrict-main-updates",
  "target": "branch",
  "enforcement": "active",
  "bypass_actors": [
    { "actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "pull_request" }
  ],
  "conditions": { "ref_name": { "include": ["refs/heads/main"], "exclude": [] } },
  "rules": [
    { "type": "update" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 1,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": true,
        "require_last_push_approval": true,
        "required_review_thread_resolution": false } }
  ]
}
JSON
```

`actor_id` 5 is GitHub's built-in *Repository admin* role. If the API rejects it, create the ruleset in the web UI with the values in the table.

#### Step 5: Keep auto-merge off

Settings → General → Pull Requests → **Allow auto-merge** stays unchecked.

#### Step 6: Add required checks once Lior decides CI is proven

CI is on `main` (PR #6, LIO-4, workflow `Flutter CI`). Once Lior decides the CI checks are proven, edit `protect-main` → Require status checks to pass → add exactly these two checks: **`Format, analyze, test`** and **`Android debug build`**, and set the expected source to the **GitHub Actions** app, so only real Actions runs count: "If the status is set by any other person or integration, merging won't be allowed." *(GitHub Docs, Available rules for rulesets)*

#### Step 7: Give agents a limited token

- Repository access: only `Lior-Karayev/porta`.
- Permissions: Contents **Read and write**, Pull requests **Read and write**, Issues **Read and write**, Metadata **Read**. Add Actions/Checks **Read** if agents need to read CI results.
- **No** Administration permission, so that agents can never change rulesets or settings.
- Contributors A and B configure their own tools with their own accounts in the same way.

### 4. Resulting behaviour

| Actor | Push directly to `main` | Merge a PR |
|---|---|---|
| Daniel / Avishag and any tool they use (write) | ❌ blocked | ❌ **blocked even after Lior approves.** Lior merges. |
| Lior and the Lior Co. CEO (same `Lior-Karayev` account, admin) | ❌ blocked (PR-only bypass, plus ruleset 1 has no bypass) | ✅ No approval needed, because ruleset 2 is bypassed. **A PR and green CI are still required**, because ruleset 1 has no bypass. |

- This closes the gap of the earlier recommendation, where a partner could merge after an approval. **Moving to an organisation or to forks is no longer needed for that.**
- The bypass is also what keeps the agent workflow possible. Agent PRs are opened from Lior's account, and GitHub does not let a PR's author approve their own PR. Without the bypass, the 1-approval rule would block every agent PR.
- For a PR from Daniel or Avishag, at any tier, Lior reviews it, approves it as code owner (that satisfies ruleset 2's approval rule for them, but not *Restrict updates*), and then Lior merges it himself. The designated merge agent never merges it, although GitHub would let the shared `Lior-Karayev` account do so: that part is policy only (Section 2, rule 4).

**What the GitHub docs say** (read 14 Dec 2026):

- **Restrict updates:** "only users with bypass permissions can push to branches or tags whose name matches the pattern". REST API rule type `update`: "Only allow users with bypass permission to update matching refs." Merging a PR updates the `main` ref, so people without bypass cannot merge, even after approval. *(Available rules for rulesets; REST API "Repository rules")*
- **Layering:** "if multiple rulesets target the same branch … the rules in each of these rulesets are aggregated … the most restrictive version of the rule applies." *(About rulesets)*
- **Bypass applies per ruleset:** users can "bypass the rules in the ruleset". *(About rulesets)*
- **Bypass "For pull requests only":** the actor "is now required to open a pull request … can then choose to bypass any branch protections and merge that pull request". API: `bypass_mode: pull_request`. *(Creating rulesets for a repository)*
- **Who can be a bypass actor:** repository admins, the maintain and write roles, teams, GitHub Apps and Dependabot. `OrganizationAdmin` does not apply to a personal repository. **Here only Lior holds the admin role.**

**Why this replaces the earlier advice.** The 25 Nov version recommended one ruleset with 0 required approvals. That blocked direct pushes, but anyone with write access could still merge any PR. The task brief for D-42 also suggested "no required approvals count", because the shared agent account cannot approve its own PRs. The two-ruleset design keeps that property for the `Lior-Karayev` account (through the PR-only bypass) and adds the approval and update restriction for everyone else.

### 5. Verify, then record it

Run these read-only checks after enabling both rulesets, and record the result and date in Section 1 (through a PR):

```bash
gh api repos/Lior-Karayev/porta --jq .default_branch            # expect: main
gh api repos/Lior-Karayev/porta/rulesets --jq '.[] | [.name, .enforcement]'
                                                                 # expect: protect-main active, restrict-main-updates active
gh api repos/Lior-Karayev/porta/rules/branches/main --jq '.[].type'
                                                                 # expect: deletion, non_fast_forward, pull_request (twice), update
                                                                 # and, once CI exists, required_status_checks
```

Practical checks:

- **Next partner PR:** after Lior approves it, the partner still cannot merge it.
- **Next agent PR:** it merges only with green CI (once Step 6 is done).
- **A direct `git push` to `main` from any account** is rejected. Never test this by pushing a real change to `main`: use a throwaway ruleset with the same rules on a `test/protected` branch, and delete both afterwards.

### 6. Limitations

1. **GitHub cannot tell identities apart.** Every Lior Co. Paperclip agent acts as `Lior-Karayev`, so to GitHub each one is the admin bypass actor. The rules that only the designated CEO merges, that the CEO cannot delegate, that the CEO merges only Low and Medium PRs and, under §4.3A, a subject-matter High PR, that the CEO never merges a PR it authored itself (opened, or pushed a commit to), and that the CEO never merges a PR by an external human contributor are **enforced in Paperclip and in policy, not in GitHub**. The conditions of `AGENTS.md` §4.3A (D-58) for a subject-matter High PR fall in the same category. Later fix (open question **Q-22**, recommended before the CEO's first merge under §4.3A, because that path covers more sensitive subject matter; **follow-up only, not applied by the D-58 PR**): turn the merge tool Off in Paperclip for every agent except the CEO, and give the CEO its own GitHub App identity as the only Integration bypass actor, with other agents on a credential without bypass.
2. **Risk tiers, the risk matrix and the head-SHA rule for agent reviews are not enforced by GitHub.** Technically, the account can merge a High-risk PR that does not meet §4.3A, or a PR whose agent reviews are stale. Policy forbids it, and the CEO's SHA check before merging is the control. The two ruleset-2 settings above cover human approvals only: they cannot see an agent review comment.
3. **No CI requirement until Lior decides CI is proven.** CI is on `main` (PR #6), but until Step 6 is done (requiring `Format, analyze, test` and `Android debug build`), ruleset 1 does not require green checks, so `AGENTS.md` §4.3 requires documented local checks in the PR instead (a check not run never counts as passed). Once Step 6 is done, CI results for the head SHA take over.
4. **Ruleset 1 has no bypass, and that cuts both ways.** If CI breaks, Lior has to edit or disable the ruleset temporarily. Only an admin can, and ruleset changes are logged.
5. **Repository visibility matters.** If the repository becomes private on GitHub Free, rulesets are no longer available. That would need Pro, Team or Enterprise, which the $0 budget (D-38) does not allow.
6. **Not quoted verbatim in the docs, so smoke-test after enabling:**
   - that for the bypass actor only ruleset 1's version of the PR rule applies (this follows from per-ruleset bypass combined with aggregation);
   - how API merges (`gh pr merge`, or a merge tool used by an agent) behave for a bypass actor. In the web UI the merge needs the "bypass rules" checkbox.
