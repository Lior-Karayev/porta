# Work Log — Contributor B (Avishag Yonatan)

Name: **Avishag Yonatan** (confirmed, D-24). GitHub: `avishagyonatan-design` (confirmed, D-24).

One entry per significant task, newest first. Keep entries short; link to PRs instead of copying content. Do not paste whole conversations.

## Entry template

```markdown
### YYYY-MM-DD · <task title>

| Field | Value |
|---|---|
| Sprint | Sprint N |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code (model, if known) |
| GitHub Issue | #… |
| Work completed | … |
| Decisions | D-xx (or "none") |
| Problems encountered | … |
| Tests performed | … |
| Commits / PR | <PR link> |
```

## Entries

From 22 Dec 2026, each new entry is its own file in `docs/worklogs/contributor-b/` (one file per task, named `YYYY-MM-DD-<issue>-<slug>.md`); the entries below are earlier.

### 2026-12-15 · P-F03 and P-F05 local slices (the 15 Dec course submission)

| Field | Value |
|---|---|
| Sprint | Sprint 2 (the 15 Dec course submission, D-44) |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude (Anthropic), in the Claude app. The checks ran on Avishag's computer through scripts she started |
| GitHub Issue | None yet |
| Work completed | **P-F03:** invitation link stand-in (32-byte token, SHA-256 digest, owner only), S-05 Share / Copy link / Show QR with every error state, S-05 after Save, "Share invitation" on S-04. **P-F05:** read-only history (`listMine`), S-06 with filters and every state, "Simulate entry" (demo only), the S-12 entry-notification switch, a demo notification. Feature PRDs revision 3 (§15.1 of each) |
| Decisions | Proposed: PD-F03-3 (amended), PD-F03-4, PD-F03-5, PD-F05-5, PD-F05-6 (`DECISION_LOG.md`); proposed answers to Q-24, Q-26, Q-27 (navigation), Q-29 |
| Problems encountered | `qr` 4.x changed its API, so the dependency is `qr: ^3.0.2`. Flutter on this computer was 3.47.9 and was moved to the pinned 3.50.3. Q-18 (the split) and D-45 (P-F02–P-F05 on hold) are still open for Lior |
| Tests performed | Format, analyze (no issues) and 518 tests passing: T4 in `docs/testing/TEST_REPORTS.md` |
| Commits / PR | Branch `feat/p-f03-p-f05` (contains PR #20 and PR #18); PR link in the PR itself |
