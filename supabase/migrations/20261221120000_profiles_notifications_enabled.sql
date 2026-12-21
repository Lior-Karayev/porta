-- INF #194 (D-66, Q-31, TR-02): the global entry-notification switch on the user's record.
--
-- One column on public.profiles: notifications_enabled boolean not null default true. The push-sending Edge Function
-- (P-F05) reads it; the user changes it through a function Avishag owns (her P-F05 migration, SECURITY DEFINER, owned by
-- the table owner). This migration therefore adds the column and NO privilege and NO policy:
--   * public.profiles keeps `revoke all ... from public, anon, authenticated` (baseline migration), and a column added
--     later inherits that: no client role can select, insert or update notifications_enabled (CONTRACTS 5.1);
--   * the writer function needs no grant, because it runs as the table owner;
--   * the sign-up trigger (SB-19) still writes only id and full_name, so every new profile starts with the switch on.
-- Adding a column with a constant default is a metadata-only change on PostgreSQL 11 and later (no table rewrite).

alter table public.profiles
  add column notifications_enabled boolean not null default true;

comment on column public.profiles.notifications_enabled is
  'D-66: the global entry-notification switch (default on). No client privilege: written only through a P-F05 function (Avishag, SECURITY DEFINER), read by the push-sending Edge Function.';
