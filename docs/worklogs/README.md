# Work logs

One work log per contributor (`AGENTS.md` §8). The format of an entry is the template at the top of each contributor's file; the content and fields are unchanged.

| Contributor | Earlier entries (before 22 Dec 2026) | New entries (from 22 Dec 2026, D-82) |
|---|---|---|
| A (Daniel Benfusi) | `contributor-a.md` | `contributor-a/` |
| B (Avishag Yonatan) | `contributor-b.md` | `contributor-b/` |
| C (Lior Karayev) | `contributor-c.md` | `contributor-c/` |

**Rules**

- One file per entry, one entry per file, named `YYYY-MM-DD-<issue>-<short-slug>.md` (for example `2026-12-22-135-qa-connectivity-guards.md`). Use `no-issue` instead of the number when the task has no GitHub issue. Create the contributor's folder with your first entry if it does not exist yet.
- Start the file with the `### YYYY-MM-DD · <task title>` heading and the field table from the entry template.
- Do not edit the earlier `contributor-{a,b,c}.md` files (history is not rewritten), and do not add an index or list that every PR must update: two PRs that touch the same file conflict, which is why each entry is its own file (D-82).
- Code Concepts entries follow the same idea: `docs/learning/concepts/`.
