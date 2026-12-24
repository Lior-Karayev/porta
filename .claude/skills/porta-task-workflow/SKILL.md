---
name: porta-task-workflow
description: Find, claim, implement and track the contributor's next Porta task on the GitHub Project "Porta — Product & Engineering" (user project Lior-Karayev #3), with no manual board management. Use when a person says "continue my work", "next task", "what should I work on", "pick up my task", "update the board", "move my issue", "claim #N", or starts a Porta session without naming a task. Mandatory for every agent (AGENTS.md §4.6, D-80).
---

# Porta task workflow (GitHub Projects)

The Project **"Porta — Product & Engineering"** (user project `Lior-Karayev` number 3, node `PVT_kwHOCt8zec4BwbO_`) is the only task board. Never create another board, a local task list or a paid tool. Issues hold the acceptance criteria; the Project fields hold the state. This skill drives the board; `porta-implement-issue` does the coding and `porta-dev-session` the time budget and checkpoints.

Commands below work in **bash and PowerShell** unless marked. Replace `<n>` (issue number), `<p>` (PR number), `<item>` (Project item id `PVTI_…`) and `<slug>`. Never use `@`-mentions in anything you write to GitHub unless someone must act (`ORCA_OPERATING_MODEL.md` §13).

## 0. Ids (re-verify when an edit fails)

`gh project field-list 3 --owner Lior-Karayev --format json` prints the current ids.

| Field | Field id | Options (option id) |
|---|---|---|
| Status | `PVTSSF_lAHOCt8zec4BwbO_zhuXlqU` | Backlog `cd30effd` · Ready `3f86da06` · In progress `59449749` · In review `e60c811a` · Changes requested `926948eb` · Blocked `b0faa3b8` · Integrated `43007960` · Released `2b3aaf13` · Done `e18ef18b` |
| Implementer | `PVTSSF_lAHOCt8zec4BwbO_zhuXl0I` | Lior `3519d225` · Daniel `b5a191f4` · Avishag `0980e7d0` · Project Director `c05a9575` · Desktop FE (Lior) `0bf11104` · Desktop SE (Lior) `3578ad57` |
| Level | `PVTSSF_lAHOCt8zec4BwbO_zhuXl0M` | Epic · Feature · Task |
| Feature | `PVTSSF_lAHOCt8zec4BwbO_zhuXl0Q` | P-F01 … P-F06 · INF · Governance |
| Priority | `PVTSSF_lAHOCt8zec4BwbO_zhuXl0c` | P0 · P1 · P2 · P3 |
| Risk | `PVTSSF_lAHOCt8zec4BwbO_zhuXl0g` | Low · Medium · High · Reserved |
| Submission status | `PVTSSF_lAHOCt8zec4BwbO_zhuXl1o` | Not planned · Planned · Submitted · Accepted · Returned |
| Iteration | `PVTIF_lAHOCt8zec4BwbO_zhuXl10` | W1 2026-12-20 · W2 12-27 · W3 2027-01-03 · W4 01-10 · W5 01-17 · Buffer 01-25 (7 days each) |
| Depends on (text) | `PVTF_lAHOCt8zec4BwbO_zhuXl1s` | |
| PRD reference (text) | `PVTF_lAHOCt8zec4BwbO_zhuXl0o` | |
| Target date (date) | `PVTF_lAHOCt8zec4BwbO_zhuXl0k` | |

The Implementer options `Laptop bot (Lior|Daniel|Avishag)` become obsolete when D-76 (PR #120) is merged; until then, and afterwards for old items, read them as the human. Do not set them for new claims. In `gh project item-list` JSON, gh lowercases only the first letter of each field name (so `PRD reference` becomes `pRD reference`); the keys used here are `status`, `implementer`, `priority`, `iteration`, `"depends on"`, `"target date"`, `level`, `feature` and `content.number`.

Set a single-select field (one field per call):

```sh
gh project item-edit --project-id PVT_kwHOCt8zec4BwbO_ --id <item> --field-id PVTSSF_lAHOCt8zec4BwbO_zhuXlqU --single-select-option-id 59449749
```

Text: `--field-id PVTF_lAHOCt8zec4BwbO_zhuXl1s --text "#75"` · date: `--field-id PVTF_lAHOCt8zec4BwbO_zhuXl0k --date 2026-12-23`.

Item id of issue `<n>` (add the issue to the board if it is missing: `gh project item-add 3 --owner Lior-Karayev --url https://github.com/Lior-Karayev/porta/issues/<n>`):

```bash
# bash
gh project item-list 3 --owner Lior-Karayev --format json -L 500 --jq '.items[] | select(.content.number == <n>) | .id'
```

```powershell
# PowerShell
$items = (gh project item-list 3 --owner Lior-Karayev --format json -L 500 | ConvertFrom-Json).items
($items | Where-Object { $_.content.number -eq <n> }).id
```

## 1. Identify the contributor (session start, AGENTS.md §2)

1. `gh api user --jq .login` → hint only: `Lior-Karayev` = Lior, `XVortXx` = Daniel, `avishagyonatan-design` = Avishag (`docs/team/CONTRIBUTORS.md`). The account is **not** proof: the desktop bots also act through `Lior-Karayev`.
2. Ask once: "You are signed in as `<login>`. Are you `<name>`?" Do not ask again in the same session.
3. Scope (D-57): Lior P-F01, P-F06, INF and the shared schema; Daniel P-F02, P-F04; Avishag P-F03, P-F05. A joint task (title starts with `Joint`) names each contributor's part in its body; work only on your contributor's part. Never take another contributor's feature work.

## 2. List the contributor's tasks

Open **Feature and Task** items (never Epics) where Implementer is the contributor (or their laptop-bot option), plus joint tasks that name them. A Feature item is the umbrella of its tasks: it gives context (PRD, acceptance criteria), and you claim the Feature itself only when it has no task sub-issues (for example a PRD-only feature).

```bash
# bash; NAME=Daniel (or Lior, Avishag); LOGIN=XVortXx
gh project item-list 3 --owner Lior-Karayev --format json -L 500 --jq '.items[]
  | select(.content.type == "Issue" and .level != "Epic")
  | select(.status != "Integrated" and .status != "Released" and .status != "Done")
  | select(.implementer == "'"$NAME"'" or .implementer == "Laptop bot ('"$NAME"')" or ((.title | test("^Joint")) and ((.content.body // "") | test("'"$NAME"'|'"$LOGIN"'"))))
  | [.content.number, .status, (.priority // "-"), (.iteration.title // "-"), (."target date" // "-"), (."depends on" // "-"), .title] | @tsv'
```

```powershell
# PowerShell; $Name = 'Daniel'; $Login = 'XVortXx'
$items = (gh project item-list 3 --owner Lior-Karayev --format json -L 500 | ConvertFrom-Json).items
$items | Where-Object { $_.content.type -eq 'Issue' -and $_.level -ne 'Epic' -and $_.status -notin 'Integrated','Released','Done' -and (
    $_.implementer -in $Name, "Laptop bot ($Name)" -or ($_.title -like 'Joint*' -and $_.content.body -match "$Name|$Login")) } |
  Select-Object @{n='n';e={$_.content.number}}, status, priority, @{n='iter';e={$_.iteration.title}}, 'target date', 'depends on', title |
  Format-Table -AutoSize
```

For each candidate also read:
- open blockers (GitHub "blocked by" links):
  - bash: `gh api repos/Lior-Karayev/porta/issues/<n>/dependencies/blocked_by --jq '.[] | select(.state == "open") | .number'`
  - PowerShell: `(gh api repos/Lior-Karayev/porta/issues/<n>/dependencies/blocked_by | ConvertFrom-Json) | Where-Object state -eq 'open' | ForEach-Object number`
- acceptance criteria: `gh issue view <n> --repo Lior-Karayev/porta --json body,state,labels`.

Report the list to the human (number, status, priority, iteration, blockers, one line of acceptance criteria).

## 3. Pick the next task

Resume first: your own items in **Changes requested**, then **In progress**, then your open PRs with failing checks (`gh pr list --repo Lior-Karayev/porta --author @me`). Otherwise pick among Status **Ready** with **every blocker closed**, ordered by:

1. iteration: current or earlier first (iteration `startDate` ≤ today), no iteration last;
2. Priority P0 → P3;
3. Target date, earliest first.

A Feature (or a task of one) needs an **approved Feature PRD** before code (D-61, `porta-feature-prd-review`). If the PRD is missing or still DRAFT, the PRD task comes first. Propose the pick to the human with one alternative; start when they agree.

## 4. Claim it, with no duplicates (one claimant per task)

This is the single claiming rule for every agent, desktop bots included (`AGENTS.md` §4.6; it keeps the marker of the D-76 claiming paragraph proposed in PR #120 and replaces its order rule). **Claim order is decided by the claim branch alone:** the claim branch whose `branch_creation` event GitHub recorded first wins (repository activity API, server timestamp; on a tie, the lower activity `id`). Comments and fields do not decide the order, because comments can be edited and the field history cannot be read. A **joint task** has one claimant per part: the part's contributor name goes into the branch name (`feature/<n>-<name>-<slug>`) and into the marker (`part=<Name>`), and only branches of the same part compete.

1. **Re-read** the item (section 0 query) right before claiming. Stop if Level is Epic, Status is not Ready (or already yours), or Implementer is another person or bot (for a joint task: a person outside the joint task).
2. **Check that nobody holds it** (stop if any check finds someone else):
   - linked PRs: `gh issue view <n> --repo Lior-Karayev/porta --json closedByPullRequestsReferences --jq '.closedByPullRequestsReferences[].number'`, then `gh pr view <p> --repo Lior-Karayev/porta --json state,author,headRefName` for each → no open PR from someone else;
   - claim branches: `git ls-remote --heads origin "feature/<n>-*" "fix/<n>-*" "docs/<n>-*" "integration/<n>-*"` → no branch from someone else that is not released (a branch is released when the marker naming it says `released`);
   - claim markers (for releases and status), bash: `gh api repos/Lior-Karayev/porta/issues/<n>/comments --paginate --jq '.[] | select(.body | contains("porta-claim")) | [.id, .user.login, .created_at, .body] | @tsv'`; PowerShell: `(gh api repos/Lior-Karayev/porta/issues/<n>/comments --paginate | ConvertFrom-Json) | Where-Object body -match 'porta-claim' | Select-Object id, @{n='login';e={$_.user.login}}, created_at, body`.
3. **Claim by pushing the claim branch** from an up-to-date `develop`, with no commits of its own yet. Change no field and post nothing before the race check:

   ```sh
   git fetch origin
   git switch -c feature/<n>-<slug> origin/develop
   git push -u origin feature/<n>-<slug>
   ```

   (Use `fix/`, `docs/` or `integration/` when that fits; the branch must not track `origin/develop`, so push with `-u` to the new branch name.)
4. **Race check, before anything else.** For every claim branch of `<n>` (same part) that `git ls-remote` lists and that is not released, read its creation event and sort:

   ```bash
   # bash: one line per branch: timestamp, activity id, actor, ref (newest creation of that ref)
   for ref in $(git ls-remote --heads origin "feature/<n>-*" "fix/<n>-*" "docs/<n>-*" "integration/<n>-*" | cut -f2); do
     gh api "repos/Lior-Karayev/porta/activity?activity_type=branch_creation&ref=$ref" --jq '.[0] | [.timestamp, .id, .actor.login, .ref] | @tsv'
   done | sort
   ```

   ```powershell
   # PowerShell
   git ls-remote --heads origin "feature/<n>-*" "fix/<n>-*" "docs/<n>-*" "integration/<n>-*" | ForEach-Object {
     $ref = ($_ -split "`t")[1]
     (gh api "repos/Lior-Karayev/porta/activity?activity_type=branch_creation&ref=$ref" | ConvertFrom-Json)[0] |
       Select-Object timestamp, id, @{n='actor';e={$_.actor.login}}, ref
   } | Sort-Object timestamp, id
   ```

   - **Not first:** you lost. Delete your own claim branch (it has no commits of its own): `git push origin --delete feature/<n>-<slug>`. Change no field, post no comment, tell your human, and pick another task (section 3).
   - **First:** you won. Continue with step 5.
5. **Winner only:** create a **new** status comment with the marker. Never add a marker to an existing or older comment, and never turn a `released` marker back into a claim; a later claim is always a new comment:

   ```markdown
   <!-- porta-claim issue=<n> part=<Name or all> agent=<Name>-claude-code branch=feature/<n>-<slug> -->
   ## Status
   Claimed by <Name> (Claude Code). Next: <first step>.
   ```

   `gh issue comment <n> --repo Lior-Karayev/porta --body-file status.md` (a file avoids quoting problems in PowerShell). Later updates **edit** this comment: `gh api -X PATCH repos/Lior-Karayev/porta/issues/comments/<comment-id> -F body=@status.md`.
6. **Winner only:** set **Implementer** = the contributor, then **Status** = In progress (two `item-edit` calls). Re-read the item once: if a field was changed in the meantime, set it again.

**Releasing a task** you will not finish: edit your marker to `<!-- porta-claim issue=<n> part=… agent=… branch=… released -->`; delete your claim branch if it has no commits of its own beyond `origin/develop`, otherwise keep it for the next claimant and say so in the status comment; set Status back to Ready, and clear Implementer (`--clear`) only if you set it.

## 5. Implement and open the PR

Follow `porta-implement-issue` (scope, PRD and contract checks, tests, local validation). Then:

```sh
gh pr create --repo Lior-Karayev/porta --base develop --title "<type>(<feature>): <outcome>" --body-file pr.md
```

The body contains `Closes #<n>` (or `Refs #<n>` for partial work), the risk line and the evidence (`porta-implement-issue`). Set Status = **In review** as soon as the PR is open, while CI runs. No reviewers, assignees or mentions unless your human asks.

## 6. Progress and blockers

- Progress lives in the **fields** only; no new comments for routine progress. At checkpoints edit your one status comment (done, next, branch, head SHA, checks).
- Blocked: Status = **Blocked**, and one line in your status comment: `Blocked by #<m> (owner: <Name>)` or the decision needed and from whom. Mention (`@`) the owner only if they must act now. Then pick the next eligible task (section 3).
- PD review or post-merge QA asks for changes: Status = **Changes requested** (the PD usually sets it); you set **In progress** while fixing, **In review** when pushed.
- No mass assignments, no GitHub assignees on tasks (owned through Implementer), no bulk comments.

## 7. Merge (integration-first, D-79)

**Engineer bots** (`porta-feature-engineer`, `porta-supabase-engineer`, the Database & Supabase Engineer), **background sessions and PR watchers** (for example `/ship`, `/steward`), and **scheduled or autonomous workers and subagents never merge**: they stop at `READY_FOR_HUMAN_REVIEW`. Only an **interactive** session directed by the contributor merges, and only when all of these hold:
- it is your contributor's **own ordinary PR** into `develop`. Not ordinary (`AGENTS.md` §4.4): governance (`AGENTS.md`, `CLAUDE.md`, `docs/team/*`, decision status), `.github/**` and required checks, rulesets, permissions, CODEOWNERS, credentials and administrative access, billing, **production deployment authority** (who or what may deploy to the hosted Supabase project; deploy workflows, scripts, environments and secrets; D-74, D-77), destructive database operations;
- your contributor tells you in this session to merge **that PR by number** ("merge #<p>"); a general "merge when green" does not count;
- every required check is green **at the current head**: `gh pr checks <p> --repo Lior-Karayev/porta --required` all `pass`, and `gh pr view <p> --repo Lior-Karayev/porta --json headRefOid,mergeStateStatus,baseRefName` shows base `develop` and a mergeable state;
- every review thread is resolved (`develop-integrity` requires thread resolution; the merge fails otherwise);
- no **known** unresolved High finding: a High finding recorded on the PR or on a linked issue at merge time, not fixed and not accepted by Lior;
- a `supabase/migrations/**` change has its destructive-operation check in the PR body as **pasted scan output** of the changed migrations, not only a statement (bash: `git diff --name-only origin/develop... -- supabase/migrations | xargs -r grep -niE 'drop |truncate|delete from|alter .* drop|alter .* type'`; PowerShell: `git diff --name-only origin/develop... -- supabase/migrations | ForEach-Object { Select-String -Path $_ -Pattern 'drop |truncate|delete from|alter .* drop|alter .* type' }`). Any hit is a candidate destructive operation: Lior decides and merges.

Then `gh pr merge <p> --repo Lior-Karayev/porta --squash`. Never `--admin`, never a release, a hotfix or someone else's PR. Otherwise stop at `READY_FOR_HUMAN_REVIEW`.

**Automatic merge (D-87, `AGENTS.md` §4.2).** Only while `Gemini review` and `Independent reviews` are both listed by `gh pr checks <p> --required`, any agent, engineer bots included, may run `gh pr merge <p> --repo Lior-Karayev/porta --squash --auto` on its **own** PR into `develop`. GitHub then merges when everything is green. Never on reserved content or a destructive migration. If either check is missing from that list, do not use `--auto`: it would merge on CI alone.

## 8. Integrated, Released, Submission

- **Integrated:** only after `gh pr view <p> --repo Lior-Karayev/porta --json state,baseRefName,mergeCommit` shows `MERGED`, base `develop` and a merge commit. Set Status = Integrated. The issue closes through `Closes #<n>` at the merge (`develop` is the default branch); do not close it by hand. If the board's built-in "Item closed" workflow has already moved the item to Done, set it back to Integrated: Done comes later.
- **Released:** any agent may set it, but only after verifying that the merge commit is on `main` in a tagged release: `git fetch origin --tags`, `git merge-base --is-ancestor <mergeCommit-sha> origin/main` (exit 0), and `git tag --contains <mergeCommit-sha>` or `gh release view <tag> --repo Lior-Karayev/porta` shows a `v*` tag. Normally the PD sets it in its release step.
- **Submission status:** never set Submitted or Accepted without evidence (a submission record or Lior's statement) linked in the item. Leave it to Lior or the PD.
- **Done:** set by the PD or Lior.

## 9. Continue

After the merge, or while CI runs on your PR, go back to section 3 and take the next eligible task. At the end of the session follow `porta-dev-session` (checkpoint, status comment, fields).

## 10. Failure modes

| Symptom | Cause | Fix |
|---|---|---|
| `your authentication token is missing required scopes [project]` or `read:project` | The `gh` token lacks the Projects scope | `gh auth refresh -s project` (then `gh auth status` lists `project`). `read:project` only reads; editing fields needs `project` |
| `Could not resolve to a ProjectV2 with the number 3` / empty list | Not a Project Writer, or signed in as another account | `gh auth status` (right account?); ask Lior to add you as a Writer on the Project; never borrow someone else's token |
| `gh pr merge` refused because review threads are unresolved | `develop-integrity` requires every review conversation to be resolved | Answer or fix each thread; the person who opened it resolves it. Never bypass |
| `Resource not accessible` / 403 on push or `gh pr create` | No repository Write access, or a fine-grained token | Sign in with `gh auth login` (OAuth, classic scopes); ask Lior to check the collaborator role |
| `item-edit` fails with an unknown field or option id | The field or option was renamed or recreated | `gh project field-list 3 --owner Lior-Karayev --format json`, use the new id, and tell the PD so this table is updated |
| Item missing from `item-list` | Issue not on the board, or more than `-L` items | `gh project item-add …` (section 0) or raise `-L` |
| Activity API returns nothing for a claim branch | Branch created long ago, or the API is unavailable | Treat that branch as the earlier claim; if unsure, ask your human and the PD before continuing |
| Dependencies API returns 404 | Old `gh`/API version or no access | Read "blocked by" in the issue sidebar or the `Depends on` field instead |
| PowerShell drops inner double quotes in `--jq` | Windows PowerShell 5.1 native-argument quoting | Use the PowerShell `ConvertFrom-Json` variants, or run the bash variant in Git Bash |

Authentication setup for contributors: `docs/team/CONTRIBUTOR_SETUP.md`.
