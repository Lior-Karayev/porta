### 2026-12-28 · P-F03.2: the invitation link against the create function of P-F02.2

| Field | Value |
|---|---|
| Sprint | Sprint 3 (27 Dec 2026 – 9 Jan 2027) |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #95 |
| Work completed | `test/integration/supabase_invitations_test.dart`: a permission created with `create_one_time_permission()` (#86) has a link that the app's adapter reads, on two devices; a repeated create keeps it; other accounts are refused. A backup video for the submission of 30 Dec |
| Decisions | none |
| Problems encountered | S-05 cannot be reached in a Supabase build until #87. The video therefore used a temporary, uncommitted stand-in for the permission adapter, and says so. In a browser the health check behind the offline banner always fails, because it uses `dart:io`; Android is not affected, so a demo against the server should run on Android |
| Tests performed | The new test, pgTAP (1,528) and `create_permission_concurrency.sh` on the local stack; the digest of every invitation matches its Vault secret, and no container log holds a token. Unverified: the check through S-03 to S-05 with the real adapter (#87), Android, the hosted project |
| Commits / PR | branch `feature/95-server-link-check` |
