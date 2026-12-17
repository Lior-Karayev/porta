-- Q-25 / D-64 shared contract test: the SQL helper pair for the invitation token and its digest.
--
-- Contract (D-64): token = 32 CSPRNG bytes as base64url WITHOUT padding (43 characters);
-- digest = SHA-256 over the ASCII text of the token, 64 lowercase hex characters (never over the raw bytes).
-- Helper pair (design: PR #28, docs/architecture/SUPABASE_SETUP_DECISIONS.md section 8):
--   porta_private.invitation_token_encode(bytea) returns text
--   porta_private.invitation_token_digest(text)  returns text
-- Where the pair is defined (SB-11) is still Proposed. This test does not decide it: it only calls the
-- two functions by these names.
--
-- Vectors: the same values as test/fixtures/invitation_token_vectors.json (the Dart contract test loads
-- that file). The database container cannot read the repository file, so the values are repeated here as
-- literals. test/contracts/invitation_token_contract_test.dart fails if a fixture value is missing from
-- this file, so the two cannot drift. When you change a vector, change both in the same PR.
--
-- STATE: the helper pair does not exist yet. Until it does, this file SKIPS its assertions with a reason
-- (it is kept, not deleted). It becomes active by itself in the first migration that defines both
-- functions (P-F03's first invitation migration under SB-11, or the shared baseline if SB-11 goes that way).
-- No edit is needed to activate it. If SB-11 moves the pair to another schema, change the two
-- to_regprocedure() names and the calls below.
begin;

create extension if not exists pgtap with schema extensions;

select plan(17);

create function pg_temp.q25_contract() returns setof text
language plpgsql as $q25$
declare
  v record;
begin
  if to_regprocedure('porta_private.invitation_token_encode(bytea)') is null
     or to_regprocedure('porta_private.invitation_token_digest(text)') is null then
    return next skip(
      'Q-25 helper pair porta_private.invitation_token_encode(bytea) / invitation_token_digest(text) '
      'does not exist yet (SB-11 Proposed); this test activates when a migration defines both', 17);
    return;
  end if;

  return next has_function('porta_private', 'invitation_token_encode', array['bytea'],
    'Q-25: invitation_token_encode(bytea) exists');
  return next has_function('porta_private', 'invitation_token_digest', array['text'],
    'Q-25: invitation_token_digest(text) exists');

  for v in
    select * from (values
      ('d64_32_bytes',
       '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
       'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8',
       'ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0'),
      ('padding_31_bytes',
       'e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f8f9fafbfcfdfeff',
       '4eLj5OXm5-jp6uvs7e7v8PHy8_T19vf4-fr7_P3-_w',
       '2f013a2fc2fe9dc1dab60f0477acdf45ccb3fe380b060cdb85a58642f3d0ed83'),
      ('long_57_bytes',
       'c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f8f9fafbfcfdfeff',
       'x8jJysvMzc7P0NHS09TV1tfY2drb3N3e3-Dh4uPk5ebn6Onq6-zt7u_w8fLz9PX29_j5-vv8_f7_',
       '4389ae6e1109cfe23a9965a772b5f3e0a5c98c55ffe3811627473f509bf570cb')
    ) as t(name, bytes_hex, token, digest)
  loop
    return next is(
      porta_private.invitation_token_encode(decode(v.bytes_hex, 'hex')), v.token,
      v.name || ': encode gives the base64url token without padding or newlines');
    return next matches(
      porta_private.invitation_token_encode(decode(v.bytes_hex, 'hex')), '^[A-Za-z0-9_-]+$',
      v.name || ': token uses only A-Z a-z 0-9 - _ (no =, +, / or newline)');
    return next is(
      porta_private.invitation_token_digest(v.token), v.digest,
      v.name || ': digest is SHA-256 of the token text');
    return next matches(
      porta_private.invitation_token_digest(v.token), '^[0-9a-f]{64}$',
      v.name || ': digest is 64 lowercase hex characters');
    return next isnt(
      porta_private.invitation_token_digest(v.token), encode(sha256(decode(v.bytes_hex, 'hex')), 'hex'),
      v.name || ': digest is not the hash of the raw bytes');
  end loop;
end
$q25$;

select * from pg_temp.q25_contract();

select * from finish();

rollback;
