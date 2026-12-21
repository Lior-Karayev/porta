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

The Implementer options `Laptop bot (Lior|Daniel|Avishag)` are obsolete (D-76): read them as the human, never set them. In `gh project item-list` JSON the keys are lower-case field names (`status`, `implementer`, `priority`, `iteration`, `"depends on"`, `"target date"`, `level`, `feature`, `content.number`).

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

Open items where Implementer is the contributor (or their obsolete laptop-bot option), plus joint tasks that name them:

```bash
# bash; NAME=Daniel (or Lior, Avishag); LOGIN=XVortXx
gh project item-list 3 --owner Lior-Karayev --format json -L 500 --jq '.items[]
  | select(.content.type == "Issue")
  | select(.status != "Integrated" and .status != "Released" and .status != "Done")
  | select(.implementer == "'"$NAME"'" or .implementer == "Laptop bot ('"$NAME"')" or ((.title | test("^Joint")) and ((.content.body // "") | test("'"$NAME"'|'"$LOGIN"'"))))
  | [.content.number, .status, (.priority // "-"), (.iteration.title // "-"), (."target date" // "-"), (."depends on" // "-"), .title] | @tsv'
```

```powershell
# PowerShell; $Name = 'Daniel'; $Login = 'XVortXx'
$items = (gh project item-list 3 --owner Lior-Karayev --format json -L 500 | ConvertFrom-Json).items
$items | Where-Object { $_.content.type -eq 'Issue' -and $_.status -notin 'Integrated','Released','Done' -and (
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

This is the single claiming rule for every agent, desktop bots included (`AGENTS.md` §4.6; it uses the same marker as the D-76 claiming rule proposed in PR #120).

1. **Re-read** the item (step 0 query) right before claiming. Stop if Status is not Ready (or yours) or Implementer is another person or bot.
2. **Check that nobody holds it:**
   - `gh pr list --repo Lior-Karayev/porta --state open --search "<n>" --json number,author,headRefName` → no open PR for `#<n>` by someone else;
   - `git ls-remote --heads origin "feature/<n>-*"` (also `fix/<n>-*`, `docs/<n>-*`) → no branch from someone else;
   - claim markers → no **unreleased** marker from someone else:
     - bash: `gh api repos/Lior-Karayev/porta/issues/<n>/comments --paginate --jq '.[] | select(.body | contains("porta-claim")) | [.id, .user.login, .created_at, .body] | @tsv'`
     - PowerShell: `(gh api repos/Lior-Karayev/porta/issues/<n>/comments --paginate | ConvertFrom-Json) | Where-Object body -match 'porta-claim' | Select-Object id, @{n='login';e={$_.user.login}}, created_at, body`
3. **Claim:** post (or edit, if you already have one) your one status comment with the marker and a short status:

   ```markdown
   <!-- porta-claim issue=<n> agent=<Name>-claude-code branch=feature/<n>-<slug> -->
   ## Status
   Claimed by <Name> (Claude Code). Next: <first step>.
   ```

   `gh issue comment <n> --repo Lior-Karayev/porta --body-file status.md` (a file avoids quoting problems in PowerShell). Later updates **edit** this comment: `gh api -X PATCH repos/Lior-Karayev/porta/issues/comments/<comment-id> -F body=@status.md`.
4. Set **Implementer** = the contributor, then **Status** = In progress (two `item-edit` calls).
5. Branch from an up-to-date `develop` and push it at once (the push is part of the claim):

   ```sh
   git fetch origin
   git switch -c feature/<n>-<slug> origin/develop
   git push -u origin feature/<n>-<slug>
   ```

   (Use `fix/`, `docs/` or `integration/` when that fits; the branch must not track `origin/develop`, so push with `-u` to the new branch name.)
6. **Race check:** list the claim markers again. The **earliest unreleased marker (comment `created_at`) wins**. If another claimant was earlier, you release: edit your marker to `<!-- porta-claim issue=<n> agent=… branch=… released -->`, put the fields back only if you changed them, delete your own new branch only if it has no commits beyond `origin/develop` (`git push origin --delete feature/<n>-<slug>`), tell your human, and go back to step 3.

Releasing a task you will not finish: edit the marker to `released`, set Status back to Ready, and leave Implementer as assigned by the PD (or clear it with `--clear` if you set it).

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

You merge **only** when all hold:
- it is your contributor's **own ordinary feature PR** (no reserved content: governance, `docs/team/*`, `AGENTS.md`, `CLAUDE.md`, `.github/**`, rulesets, credentials, billing, destructive migrations; `AGENTS.md` §4.4);
- your contributor **tells you to merge it** in this session;
- every required check is green **at the current head**: `gh pr checks <p> --repo Lior-Karayev/porta --required` all `pass`, and `gh pr view <p> --repo Lior-Karayev/porta --json headRefOid,mergeStateStatus,baseRefName` shows base `develop`;
- no known unresolved High finding; a `supabase/migrations/**` change has its destructive-operation check in the PR body.

Then `gh pr merge <p> --repo Lior-Karayev/porta --squash`. Never `--auto`, never `--admin`, never a release or someone else's PR. Otherwise stop at `READY_FOR_HUMAN_REVIEW`.

## 8. Integrated, Released, Submission

- **Integrated:** only after `gh pr view <p> --repo Lior-Karayev/porta --json state,baseRefName,mergeCommit` shows `MERGED`, base `develop` and a merge commit. Set Status = Integrated. The issue closes through `Closes #<n>` at the merge (`develop` is the default branch); do not close it by hand.
- **Released:** only after the merge commit is on `main` in a tagged release: `git fetch origin --tags`, `git merge-base --is-ancestor <mergeCommit-sha> origin/main` (exit 0), and `gh release view <tag> --repo Lior-Karayev/porta` / `git tag --contains <sha>` shows a `v*` tag. Normally the PD sets Released in its release step; leave it to the PD.
- **Submission status:** never set Submitted or Accepted without evidence (a submission record or Lior's statement) linked in the item. Leave it to Lior or the PD.
- **Done:** set by the PD or Lior.

## 9. Continue

After the merge, or while CI runs on your PR, go back to section 3 and take the next eligible task. At the end of the session follow `porta-dev-session` (checkpoint, status comment, fields).

## 10. Failure modes

| Symptom | Cause | Fix |
|---|---|---|
| `your authentication token is missing required scopes [project]` or `read:project` | The `gh` token lacks the Projects scope | `gh auth refresh -s project` (then `gh auth status` lists `project`). `read:project` only reads; editing fields needs `project` |
| `Could not resolve to a ProjectV2 with the number 3` / empty list | Not a Project Writer, or signed in as another account | `gh auth status` (right account?); ask Lior to add you as a Writer on the Project; never borrow someone else's token |
| `Resource not accessible` / 403 on push or `gh pr create` | No repository Write access, or a fine-grained token | Sign in with `gh auth login` (OAuth, classic scopes); ask Lior to check the collaborator role |
| `item-edit` fails with an unknown field or option id | The field or option was renamed or recreated | `gh project field-list 3 --owner Lior-Karayev --format json`, use the new id, and tell the PD so this table is updated |
| Item missing from `item-list` | Issue not on the board, or more than `-L` items | `gh project item-add …` (section 0) or raise `-L` |
| Dependencies API returns 404 | Old `gh`/API version or no access | Read "blocked by" in the issue sidebar or the `Depends on` field instead |
| PowerShell drops inner double quotes in `--jq` | Windows PowerShell 5.1 native-argument quoting | Use the PowerShell `ConvertFrom-Json` variants, or run the bash variant in Git Bash |

Authentication setup for contributors: `docs/team/CONTRIBUTOR_SETUP.md`.
