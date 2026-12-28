### 2026-12-28 · P-F02.2 permissions from the server in the app (#87)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026–2 Jan 2027) |
| Human contributor | Daniel Benfusi (A) |
| AI agent used | Claude Code (Claude Opus 5.6) |
| GitHub Issue | #87 |
| Work completed | `SupabasePermissionRepository` and `SupabaseCommunityContext`, wired in `buildSupabaseFeatures`; the saved read-only list; S-02, S-03 and S-04 hide what the server cannot do yet; the fix requests of the PR #288 review |
| Decisions | None new. The repository never answers from the saved copy, so S-05 always checks the current status |
| Problems encountered | The Flutter SDK is not available in the agent's environment, so formatting, analysis and tests run in CI only |
| Review | Two internal reviewers (D-85, Claude Code subagents: security, correctness) approved with no High finding; see the PR |
| Tests performed | See the PR |
| Commits / PR | Branch `feature/87-permission-adapter` |
