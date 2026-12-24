### 2026-12-24 · P-F03.2: invitations table, `create_invitation` and `link_for`

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026), work for W2 started early |
| Human contributor | Avishag Yonatan (B) |
| AI agent used | Claude Code |
| GitHub Issue | #94 (feature #62) |
| Work completed | Migration `…_p_f03_invitations.sql`: table E-07, `porta_private.create_invitation`, `public.link_for`; pgTAP file `40_invitations_test.sql`; `invitation-not-owner` and `invitation-unavailable` registered; `link_for` added to the function lists of the `20_` and `22_` tests; D-65 wording (Vault holds the token only) |
| Decisions | none new. The invitation row is inserted before the Vault secret is made, so `permission_id` alone decides a race |
| Problems encountered | `public.permissions` (#85) does not exist yet. The work was tested against a three-column stand-in table in a local database, which is not in the repository |
| Tests performed | Local database (`supabase db start`, CLI 3.6.0), with the stand-in table: `supabase test db`, 13 files, 635 tests, all passed. Six sessions creating the same invitation at once: one row, one secret. Check O-8, local part: Vault works from a `SECURITY DEFINER` function; `anon` and `authenticated` cannot read it; **`service_role` can** read `vault.decrypted_secrets`, so the secret key is as sensitive as the links. The hosted part of O-8 was not run |
| Commits / PR | branch `feature/94-invitation-rpcs`; the PR opens after #85 |
