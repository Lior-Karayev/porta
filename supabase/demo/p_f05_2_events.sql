-- P-F05.2 demo (#63): events for the seeded resident, through the real recording functions.
--
-- LOCAL STACK ONLY, never a migration and never applied to the hosted project. It stands in for a guest at the
-- gate until the gate transaction (P-F04.3) exists; say so in the demo. It needs the seed (supabase/seed.sql).
-- How to run it: supabase/README.md, "Demo data".
--
-- It creates one permission of resident@demo.porta.test with its invitation (once), and then, on every run, one
-- granted entry, one denied entry and a burst of 30 refused attempts, which the history shows as one row.
-- The log is append-only: the rows go away only with `supabase db reset`.
begin;

do $$
declare
  c_permission constant uuid := '5eed0004-0000-4000-8000-000000000001';
  c_resident   constant uuid := '5eed0003-0000-4000-8000-000000000001';
  c_gate       constant uuid := '5eed0002-0000-4000-8000-000000000001';
  v_now        constant timestamptz := porta_private.porta_now();
  v_invitation uuid;
begin
  if not exists (select 1 from auth.users where id = c_resident and email = 'resident@demo.porta.test') then
    raise exception 'the local seed is missing: this file is for the local stack only';
  end if;

  insert into public.permissions (id, resident_id, community_id, gate_id, guest_name, type, valid_from, valid_until,
                                  max_openings, created_notify_on_entry, create_request_id)
  values (c_permission, c_resident, '5eed0001-0000-4000-8000-000000000001', c_gate, 'דנה לוי', 'ONE_TIME',
          v_now - interval '1 hour', v_now + interval '1 day', 5, true, md5('p_f05_2_events'))
  on conflict (id) do nothing;
  perform porta_private.create_invitation(c_permission);
  select id into strict v_invitation from public.invitations where permission_id = c_permission;

  -- A new request id on every run: the same one twice would be refused as a repeated request (AC-06.6).
  perform porta_private.record_gate_receipt(v_invitation, c_gate, md5('granted' || v_now), 'WEB', 'GRANTED', null, 4,
                                            v_now - interval '10 minutes');
  -- A crafted request for the parking gate, which is not the gate of this permission.
  perform porta_private.record_gate_receipt(v_invitation, '5eed0002-0000-4000-8000-000000000002', md5('denied' || v_now),
                                            'WEB', 'DENIED', 'GATE_NOT_ALLOWED', 4, v_now - interval '5 minutes');
  for n in 1..30 loop
    perform porta_private.record_rate_limit_summary(v_invitation, 'WEB',
                                                    porta_private.rate_limit_window_start(v_now, 60));
  end loop;
end;
$$;

commit;
