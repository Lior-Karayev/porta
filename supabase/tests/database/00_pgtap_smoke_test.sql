-- pgTAP smoke test (LIO-107). Proves the local test harness works: `supabase test db`
-- can load pgTAP and run a test file. It checks no application schema (none exists yet).
begin;

create extension if not exists pgtap with schema extensions;

select plan(2);

select has_extension('pgtap', 'the pgtap extension is installed');
select is(1 + 1, 2, 'the pgTAP runner executes assertions');

select * from finish();

rollback;
