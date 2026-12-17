-- Migration: shared invitation token and digest helpers (SB-11, D-64)
-- Owner (D-57): Lior shared (Database & Supabase Engineer)      Task: LIO-152
-- Design: docs/architecture/SUPABASE_SETUP_DECISIONS.md section 8 (PR #28); decision: Lior, LIO-145 comment cdb2a432
-- Depends on: none. This is the EARLIEST migration of the repository, on purpose: P-F03's
--   create_invitation and P-F04's lookup both call these functions, and a language sql function that
--   calls a missing helper fails at creation time. No other migration may sort before this file
--   (a pgTAP test asserts it).
-- Rollback: a corrective migration that drops the three functions (reviewed, not applied). Safe only
--   while nothing calls them.
--
-- Contract D-64 (Confirmed; do not change here):
--   token  = 32 CSPRNG bytes as base64url WITHOUT padding (43 characters)
--   digest = SHA-256 over the ASCII text of the token, as 64 lowercase hex characters
--            (never over the raw bytes)
--   link   = https://<host>/i/#<token>
--   vector = bytes 0x00..0x1f -> AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8
--            -> ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0
--
-- Callers must CALL these functions and never re-implement them. They live in porta_private, which is
-- not an exposed API schema, and anon and authenticated get no access to the schema or the functions.
-- Only SECURITY DEFINER functions owned by the migration owner call them.

begin;

-- gen_random_bytes() comes from pgcrypto. Supabase already installs it in schema "extensions"
-- (this statement is then a no-op). It also assumes the Supabase "extensions" schema exists, so the
-- migration targets a Supabase database (local stack or hosted project), not a bare PostgreSQL.
create extension if not exists pgcrypto with schema extensions;

create schema if not exists porta_private;

-- No client role may use the schema or call anything in it. New schemas get no client USAGE by
-- default; the explicit revoke keeps that true if a default privilege is ever added.
revoke all on schema porta_private from public, anon, authenticated;

-- 1. Encode raw bytes as base64url without padding and without line breaks.
--    encode(..., 'base64') wraps lines at 76 characters, so newlines are removed before the
--    alphabet swap. Works for any length (the shared test fixture uses 31, 32 and 57 bytes);
--    production tokens are always 32 bytes (43 characters), produced by invitation_token_generate().
create function porta_private.invitation_token_encode(raw bytea)
returns text
language sql
immutable
strict
set search_path = ''
as $$
  select translate(
    rtrim(replace(encode(raw, 'base64'), E'\n', ''), '='),
    '+/',
    '-_'
  );
$$;

-- 2. Generate a new token: 32 CSPRNG bytes (pgcrypto gen_random_bytes), encoded by (1).
create function porta_private.invitation_token_generate()
returns text
language sql
volatile
set search_path = ''
as $$
  select porta_private.invitation_token_encode(extensions.gen_random_bytes(32));
$$;

-- 3. Digest of a token: SHA-256 over the token text, 64 lowercase hex characters.
--    The token is plain ASCII (base64url), so UTF-8 bytes equal ASCII bytes.
--    Declared immutable although convert_to() is only stable: the result depends on the database
--    encoding only, which is fixed to UTF8 on Supabase. Do not use this function in an index
--    expression on a database with another encoding. The function does not
--    validate the format and never raises: an unknown or malformed value simply matches nothing.
--    A caller that wants a format check does it before hashing (^[A-Za-z0-9_-]{43}$).
--    The token is case-sensitive; do not lower(), trim() or otherwise normalise it.
create function porta_private.invitation_token_digest(token text)
returns text
language sql
immutable
strict
set search_path = ''
as $$
  select encode(sha256(convert_to(token, 'UTF8')), 'hex');
$$;

-- Grants: nothing for PUBLIC (the built-in default), anon or authenticated.
revoke all on function porta_private.invitation_token_encode(bytea) from public, anon, authenticated;
revoke all on function porta_private.invitation_token_generate() from public, anon, authenticated;
revoke all on function porta_private.invitation_token_digest(text) from public, anon, authenticated;

comment on function porta_private.invitation_token_encode(bytea) is
  'D-64: bytes -> base64url without padding or newlines. Call, never re-implement.';
comment on function porta_private.invitation_token_generate() is
  'D-64: new invitation token, 32 CSPRNG bytes, 43 characters base64url. Call, never re-implement.';
comment on function porta_private.invitation_token_digest(text) is
  'D-64: SHA-256 over the token text, 64 lowercase hex characters. Call, never re-implement.';

commit;
