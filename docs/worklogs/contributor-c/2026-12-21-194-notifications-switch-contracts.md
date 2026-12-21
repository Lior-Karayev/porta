### 2026-12-21 · Notification switch column, E-08 writer rule, invite base URL (W1, #194)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #194 (TR-02, TR-06, TR-10 of the teammate readiness audit) |
| Work completed | Migration `20261221120000_profiles_notifications_enabled.sql`: `profiles.notifications_enabled boolean not null default true` (D-66), with no grant and no policy (the table keeps `revoke all`; the writer is Avishag's P-F05 SECURITY DEFINER function, which needs no grant). pgTAP `94_profiles_notifications_enabled_test.sql` (15 tests): type, not null, default, existing rows on, no select, insert or update privilege for `authenticated` and `anon`, and the 42501 refusals. CONTRACTS: 5.1 profiles row, K6 row and 9.6 (E-08 is written only by Avishag's `porta_private` recording function, which Daniel's P-F04 RPCs call in their own transaction), K10 and C13 (`PORTA_INVITE_BASE_URL`). `config/local.example.json` and `config/SERVER_SECRETS.md` section 1 list the new name |
| Decisions | none new (Lior's decisions of 21 Dec 2026 recorded as written). The host of `PORTA_INVITE_BASE_URL` stays a placeholder until Lior sets up Firebase Hosting |
| Problems encountered | The issue asks for "the grants that make that possible": none are needed, because a function owned by the table owner writes the column; the migration says so instead of adding a privilege no client may hold |
| Tests performed | `supabase db reset` + `supabase test db` locally on the Postgres-only stack (11 files, 457 tests, PASS); destructive-operation scan of the migration: no finding |
| Commits / PR | branch `feature/194-notifications-contracts` (PR "Closes #194") |
