# Migrations

This folder holds one migration so far, and it must stay the earliest:

- `20260101000000_porta_private_invitation_token_helpers.sql` (SB-11, LIO-152): the shared invitation
  token/digest helpers in `porta_private` (D-64). P-F03's `create_invitation` and P-F04's lookup
  **call** them and never re-implement them. Every other migration must have a later timestamp, so
  it runs after the helpers exist. A pgTAP test (`10_porta_private_token_helpers_test.sql`) fails if
  an earlier migration appears.

The rest of the schema is not written yet.

- **Naming:** `<UTC timestamp YYYYMMDDHHMMSS>_<snake_case_description>.sql`, created with
  `supabase migration new <description>` so the CLI generates the timestamp.
- **Ownership (D-57):** the feature owner writes their feature's migrations (Daniel: P-F02, P-F04;
  Avishag: P-F03, P-F05). Lior's team writes the shared schema (`profiles`, `communities`,
  `community_members`) once the schema proposal (LIO-85) is reviewed. AI agents never write P-F02 to
  P-F05 migrations.
- **Apply:** locally only, with `supabase db reset` (applies every migration, then `seed.sql`).
  Nothing is applied to the remote project from an agent or contributor machine.
- **Never edit a migration that has been merged.** Add a new one.
- Every table needs row-level security enabled in the same migration that creates it, and a pgTAP test
  in `supabase/tests/database/`.

See `../README.md` for the full guide.
