# Migrations

This folder is intentionally empty apart from this file (LIO-107). No schema exists yet.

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
