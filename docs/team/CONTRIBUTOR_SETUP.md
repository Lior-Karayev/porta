# Contributor setup for the task workflow (D-80)

What each contributor (Lior, Daniel, Avishag) needs once per machine so that their AI agent can follow [`.claude/skills/porta-task-workflow/SKILL.md`](../../.claude/skills/porta-task-workflow/SKILL.md) on the GitHub Project "Porta — Product & Engineering" (user project `Lior-Karayev` #3). Everything here is free (D-38).

## Steps

1. Install or update the GitHub CLI (`gh`, 2.40 or newer) and Claude Code.
2. Sign in as **yourself**: `gh auth login` (GitHub.com, HTTPS, browser login).
3. Add the Projects scope: `gh auth refresh -s project`. User-owned Projects need the `project` scope to edit fields; `read:project` can only read.
4. Get the code: `git fetch origin` and `git switch develop`.
5. Check: `gh auth status` lists `project` among the token scopes, and `gh project item-list 3 --owner Lior-Karayev --limit 5` prints items.
6. Start Claude Code in the repository root and say: **"Continue my work."**

## Permissions (already granted, verify only)

| Permission | Who | Where |
|---|---|---|
| Repository **Write** | Daniel (`XVortXx`), Avishag (`avishagyonatan-design`) | collaborators of `Lior-Karayev/porta` |
| Project **Writer** | Daniel, Avishag | Project "Porta — Product & Engineering" settings |
| Admin | Lior only | not needed by anyone else |

Rules: no admin rights for the workflow, no shared tokens, never a personal access token (PAT) in the repository, in a file or in a chat. Each person uses their own `gh` login.

## Why the classic `gh` login and not a fine-grained token

As of 21 Dec 2026, GitHub documents that **fine-grained personal access tokens cannot access Projects owned by a user account** (a listed limitation of fine-grained tokens; they work only for organization-owned Projects). Porta's board is user-owned, so the supported path is the OAuth `gh auth login` with the classic `project` scope (step 3). If GitHub lifts that limitation later, this section is updated.

Optional: GitHub's official MCP server (`github-mcp-server`, `projects` toolset) can read and edit the same Project with the same `project`-scoped login; the `gh` commands in the skill stay the reference.

## If something fails

See the failure-mode table in the skill (section 10): missing `project` scope, no access to the Project, a changed field id, or PowerShell quoting.
