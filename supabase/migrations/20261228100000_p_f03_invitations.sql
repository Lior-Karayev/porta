-- Migration: invitations, one server-issued link per permission (P-F03.2, #94; D-64, D-65)
-- Owner (D-57): Avishag Yonatan (P-F03)
-- Design: docs/features/P-F03.2-server-issued-invitation-links.md section 11;
--   docs/architecture/SUPABASE_SETUP_DECISIONS.md sections 5 (privileges) and 6 (Vault, option B).
-- Depends on: 20260101000000 (token helpers), 20261221034247 (membership helpers), and the
--   public.permissions table of P-F02 (#85, Daniel), which must sort before this file.
-- Rollback: forward-only. A corrective migration would remove the two functions and the table; the Vault
--   secrets named 'invitation:<id>' would then be removed as well (reviewed, not applied).
--
-- What this migration contains
--   1  public.invitations                      one row per permission: digest and Vault secret id, no token
--   2  porta_private.create_invitation(uuid)   called by the P-F02 create RPCs, in their transaction
--   3  public.link_for(uuid)                   the only client RPC: the owner reads their own token
--
-- Where the token exists: in Vault (encrypted) and in the answer to its owner. It is never in a table,
-- an error text, a comment or a log line. The app adds the address of the guest page (Q-F032-1).

begin;

-- 1. The table -----------------------------------------------------------------------------------------
-- The foreign key has no cascade: deleting a permission that has an invitation fails instead of leaving
-- a Vault secret behind that nobody can find.
create table public.invitations (
  id            uuid        primary key default gen_random_uuid(),
  permission_id uuid        not null unique references public.permissions (id),
  token_digest  text        not null unique check (token_digest ~ '^[0-9a-f]{64}$'),
  secret_id     uuid        null,
  created_at    timestamptz not null default porta_private.porta_now()
);
alter table public.invitations enable row level security;
revoke all on table public.invitations from public, anon, authenticated;
-- Supabase grants service_role everything on a new table. The Edge Functions may look a digest up, but
-- only create_invitation() writes.
revoke insert, update, delete, truncate on table public.invitations from service_role;

comment on table public.invitations is
  'P-F03 E-07: the invitation of a permission, kept after a cancel so that the guest page can say so. No client privilege, no policy. Written only by porta_private.create_invitation().';
comment on column public.invitations.token_digest is
  'D-64: SHA-256 of the token text. The guest functions of P-F04 find the invitation by it.';
comment on column public.invitations.secret_id is
  'D-65: id of the Vault secret that holds the token. Never returned to a client. Null only after an account deletion removed the secret (Q-F032-3).';

-- 2. create_invitation ---------------------------------------------------------------------------------
-- Called only by the create RPCs of P-F02, which run as the table owner, so SECURITY INVOKER is enough.
-- Any error here rolls the whole create back: both the permission and its invitation exist, or neither.
--
-- The row is inserted first and the secret is created after it. The unique permission_id therefore
-- decides a race: the second caller waits, finds the row and leaves, and no second secret is ever made.
create function porta_private.create_invitation(p_permission_id uuid)
returns void
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_token         text := porta_private.invitation_token_generate();
  v_invitation_id uuid;
begin
  insert into public.invitations (permission_id, token_digest)
  values (p_permission_id, porta_private.invitation_token_digest(v_token))
  on conflict (permission_id) do nothing
  returning id into v_invitation_id;

  if v_invitation_id is null then
    return;
  end if;

  update public.invitations
     set secret_id = vault.create_secret(v_token, 'invitation:' || v_invitation_id::text)
   where id = v_invitation_id;
end;
$$;
revoke all on function porta_private.create_invitation(uuid) from public, anon, authenticated, service_role;

comment on function porta_private.create_invitation(uuid) is
  'P-F03: creates the one invitation of a permission in the caller''s transaction. Repeating it changes nothing. Returns nothing: the token never leaves the function.';

-- 3. link_for ------------------------------------------------------------------------------------------
-- One refusal, invitation-not-owner, for a permission that belongs to somebody else, to an earlier
-- community of the caller, or to nobody: the caller cannot learn whether it exists (FR-15).
create function public.link_for(p_permission_id uuid)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_member    porta_private.membership := porta_private.require_approved_member();
  v_secret_id uuid;
begin
  select i.secret_id into v_secret_id
  from public.invitations i
  join public.permissions p on p.id = i.permission_id
  where i.permission_id = p_permission_id
    and p.resident_id = v_member.user_id
    and p.community_id = v_member.community_id;
  if not found then
    raise exception 'invitation-not-owner' using errcode = 'P0001';
  end if;

  -- Null when the secret was removed; the app shows its error state then.
  return (select s.decrypted_secret from vault.decrypted_secrets s where s.id = v_secret_id);
end;
$$;
revoke all on function public.link_for(uuid) from public, anon, authenticated, service_role;
grant execute on function public.link_for(uuid) to authenticated;

comment on function public.link_for(uuid) is
  'Client RPC (authenticated, approved members). The token of the caller''s own invitation, or null when its secret no longer exists. Else permission-not-allowed or invitation-not-owner.';

commit;
