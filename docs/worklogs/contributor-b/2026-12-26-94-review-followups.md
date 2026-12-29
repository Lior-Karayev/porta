### 2026-12-26 · P-F03.2: findings of the two reviews of #267

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #94 |
| Work completed | S1: the limit of Vault is written in CONTRACTS section 17 and SETUP_DECISIONS section 6. S2/C1: tests for a suspended and a cancelled permission. S3: log inspection. S4: `service_role` has no right on `invitations`. C2: the selective-release steps name the error-code files. C3: outdated example removed. C4: the role-matrix probe also watches the permission and invitation tables. C5: concept entry |
| Decisions | none new |
| Problems encountered | The header comment of the merged migration still says that the token exists only encrypted. A merged migration is never edited, so the correct text is in CONTRACTS |
| Tests performed | Local database: all 17 pgTAP files. Log inspection (AC-05.6): one create, one read and one create that fails in Vault, then a search of the whole server log for the token: no hit |
| Not verified | The log of the hosted project |
| Commits / PR | branch `fix/94-invitation-review-followups` |
