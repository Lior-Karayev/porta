-- Migration: service_role no longer reads invitations directly (P-F03.2, #94; review of #267, finding S4)
-- Owner (D-57): Avishag Yonatan (P-F03)
-- Design: docs/architecture/SUPABASE_SETUP_DECISIONS.md section 5 ("only through RPCs"); CONTRACTS.md section 17.
-- Depends on: 20261228100000 (public.invitations).
-- Rollback: forward-only; `grant select` would give the right back.
--
-- No code uses the right: the guest functions of P-F04 look a digest up inside their own SECURITY DEFINER
-- functions. Without it, the secret key cannot list permission ids, digests and Vault secret ids.

begin;

revoke all on table public.invitations from service_role;

commit;
