-- SB-11 / D-64: contract and privilege tests for the shared invitation token helpers
-- (migration 20260101000000_porta_private_invitation_token_helpers.sql, LIO-152).
--
-- Contract (D-64): token = 32 CSPRNG bytes, base64url WITHOUT padding (43 characters);
-- digest = SHA-256 over the ASCII text of the token, 64 lowercase hex characters, never over the raw bytes.
--
-- Vectors. The D-64 vector below is the first entry of the shared fixture
-- test/fixtures/invitation_token_vectors.json (PR #36, LIO-143). The database container cannot read
-- repository files, so the value is repeated here as a literal. The 31-byte (padding) and 57-byte
-- (newline) edge cases of the same fixture are asserted by
-- supabase/tests/database/90_invitation_token_contract_test.sql (PR #36), which activates by itself
-- once this migration exists. Change a vector in the fixture and in both SQL files in the same PR.
begin;

create extension if not exists pgtap with schema extensions;

select plan(46);

-- Structure -----------------------------------------------------------------------------------------
select has_schema('porta_private', 'schema porta_private exists');
select has_function('porta_private', 'invitation_token_encode', array['bytea'], 'invitation_token_encode(bytea) exists');
select has_function('porta_private', 'invitation_token_generate', array[]::text[], 'invitation_token_generate() exists');
select has_function('porta_private', 'invitation_token_digest', array['text'], 'invitation_token_digest(text) exists');

select function_returns('porta_private', 'invitation_token_encode', array['bytea'], 'text', 'encode returns text');
select function_returns('porta_private', 'invitation_token_generate', array[]::text[], 'text', 'generate returns text');
select function_returns('porta_private', 'invitation_token_digest', array['text'], 'text', 'digest returns text');

select volatility_is('porta_private', 'invitation_token_encode', array['bytea'], 'immutable', 'encode is immutable');
select volatility_is('porta_private', 'invitation_token_digest', array['text'], 'immutable', 'digest is immutable');
select volatility_is('porta_private', 'invitation_token_generate', array[]::text[], 'volatile', 'generate is volatile (new value per call)');
select is_strict('porta_private', 'invitation_token_encode', array['bytea'], 'encode is strict');
select is_strict('porta_private', 'invitation_token_digest', array['text'], 'digest is strict');

select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'porta_private' and not coalesce(p.proconfig @> array['search_path=""'], false)),
  0, 'every function in porta_private pins search_path to empty');

-- D-64 vector: bytes 0x00..0x1f -------------------------------------------------------------------
select is(
  porta_private.invitation_token_encode(decode('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f', 'hex')),
  'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8',
  'D-64 vector: bytes 0x00..0x1f encode to the contract token');
select is(
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  'ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0',
  'D-64 vector: the token text hashes to the contract digest');
select isnt(
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  encode(sha256(decode('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f', 'hex')), 'hex'),
  'D-64 vector: the digest is not the hash of the raw bytes');
select is(
  encode(sha256(decode('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f', 'hex')), 'hex'),
  '630dcd2966c4336691125448bbb25b4ff412a49c732db2c8abc1b8581bd710dd',
  'sanity: the known wrong answer (hash of the raw bytes) is what the contract warns about');
select is(length(porta_private.invitation_token_encode(decode('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f', 'hex'))),
  43, 'D-64 vector: the token has 43 characters (32 bytes, no padding)');
select matches(porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  '^[0-9a-f]{64}$', 'D-64 vector: the digest is 64 lowercase hex characters');

-- Digest behaviour ----------------------------------------------------------------------------------
select is(porta_private.invitation_token_digest(null), null, 'digest(null) is null, no error');
select is(porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh9'),
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh9'), 'digest is deterministic');
select isnt(porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh9'),
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  'a one-character change gives a different digest');
select isnt(porta_private.invitation_token_digest(lower('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8')),
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  'the token is case-sensitive (callers must not lower() it)');
select lives_ok($$select porta_private.invitation_token_digest('not a token ' || repeat('é', 3))$$,
  'digest does not raise on a malformed or non-ASCII value (it just matches nothing)');

select isnt(porta_private.invitation_token_digest(' AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8 '),
  porta_private.invitation_token_digest('AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8'),
  'the digest does not trim the token (callers must not trim() it)');

-- Encode behaviour ----------------------------------------------------------------------------------
select is(porta_private.invitation_token_encode(''::bytea), '', 'encode of empty bytes is the empty string');
select is(porta_private.invitation_token_encode(null), null, 'encode(null) is null, no error');
select is(porta_private.invitation_token_encode('\xfbff'::bytea), '-_8',
  'encode uses the URL-safe alphabet (- and _), no padding');

-- Generated tokens ----------------------------------------------------------------------------------
create temp table gen_tokens on commit drop as
  select porta_private.invitation_token_generate() as token from generate_series(1, 200);

select is((select count(*)::int from gen_tokens where length(token) = 43), 200, 'generated tokens have 43 characters');
select is((select count(*)::int from gen_tokens where token ~ '^[A-Za-z0-9_-]{43}$'), 200,
  'generated tokens match ^[A-Za-z0-9_-]{43}$ (no =, +, / or newline)');
select is((select count(distinct token)::int from gen_tokens), 200, '200 generated tokens are all different');
select is(
  (select count(*)::int from gen_tokens
    where length(decode(translate(token, '-_', '+/') || '=', 'base64')) = 32),
  200, 'every generated token decodes to exactly 32 bytes');
select is(
  (select count(*)::int from gen_tokens
    where porta_private.invitation_token_digest(token) = encode(sha256(convert_to(token, 'UTF8')), 'hex')
      and porta_private.invitation_token_digest(token) ~ '^[0-9a-f]{64}$'
      and porta_private.invitation_token_digest(token)
          <> encode(sha256(decode(translate(token, '-_', '+/') || '=', 'base64')), 'hex')),
  200, 'digest of a generated token: lowercase hex of SHA-256 of the token text, not of the raw bytes');

-- Source of randomness, asserted structurally: a value-based test cannot tell a CSPRNG from md5(random()).
select ok(pg_get_functiondef('porta_private.invitation_token_generate()'::regprocedure) ~ 'gen_random_bytes\(32\)',
  'generate draws 32 bytes from pgcrypto gen_random_bytes()');
select ok(pg_get_functiondef('porta_private.invitation_token_generate()'::regprocedure) !~* '(random\(\)|md5|uuid|now\(\)|clock_timestamp)',
  'generate uses no weak entropy source (random(), md5, uuid, time)');

-- Privileges: anon and authenticated can use nothing ---------------------------------------------------
select ok(not has_schema_privilege('anon', 'porta_private', 'USAGE'), 'anon has no USAGE on porta_private');
select ok(not has_schema_privilege('authenticated', 'porta_private', 'USAGE'), 'authenticated has no USAGE on porta_private');
select ok(not has_function_privilege('anon', 'porta_private.invitation_token_encode(bytea)', 'EXECUTE')
      and not has_function_privilege('anon', 'porta_private.invitation_token_generate()', 'EXECUTE')
      and not has_function_privilege('anon', 'porta_private.invitation_token_digest(text)', 'EXECUTE'),
  'anon cannot execute any helper');
select ok(not has_function_privilege('authenticated', 'porta_private.invitation_token_encode(bytea)', 'EXECUTE')
      and not has_function_privilege('authenticated', 'porta_private.invitation_token_generate()', 'EXECUTE')
      and not has_function_privilege('authenticated', 'porta_private.invitation_token_digest(text)', 'EXECUTE'),
  'authenticated cannot execute any helper');
select ok(not has_schema_privilege('service_role', 'porta_private', 'USAGE')
      and not has_function_privilege('service_role', 'porta_private.invitation_token_encode(bytea)', 'EXECUTE')
      and not has_function_privilege('service_role', 'porta_private.invitation_token_generate()', 'EXECUTE')
      and not has_function_privilege('service_role', 'porta_private.invitation_token_digest(text)', 'EXECUTE'),
  'service_role has no access to the schema or the helpers');
select is(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where n.nspname = 'porta_private' and a.grantee = 0),
  0, 'PUBLIC has no EXECUTE on any function in porta_private');

-- Behaviour as the client roles (the call itself is refused) --------------------------------------------
set local role anon;
select throws_ok($$select porta_private.invitation_token_digest('x')$$, '42501', null,
  'anon calling the digest helper is refused (42501)');
select throws_ok($$select porta_private.invitation_token_generate()$$, '42501', null,
  'anon calling the generator is refused (42501)');
reset role;

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select porta_private.invitation_token_digest('x')$$, '42501', null,
  'authenticated calling the digest helper is refused (42501)');
select throws_ok($$select porta_private.invitation_token_encode('\x00'::bytea)$$, '42501', null,
  'authenticated calling the encoder is refused (42501)');
reset role;

-- Ordering guard: no migration may sort before the helper migration ---------------------------------------
select is(
  (select min(version) from supabase_migrations.schema_migrations),
  '20260101000000',
  'the helper migration is the earliest migration, so no P-F03 or P-F04 migration can sort before it');

select * from finish();

rollback;
