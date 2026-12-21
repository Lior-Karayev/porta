-- CI fixture (never run on the hosted project): a routine run. Creates a community with three gates and switches one off
-- (two stay active, so every call is routine). Idempotent: a second run reports only "unchanged". A file that adds a gate
-- and later renames it, or switches a gate off and on again, is NOT idempotent, and the CI check refuses such a file.
select porta_setup.create_community(p_name => 'CI Setup Community', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate A');
select porta_setup.add_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate Beta');
select porta_setup.add_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate Spare');
select porta_setup.set_gate_active(p_community => 'CI Setup Community', p_gate => 'CI Gate Spare', p_active => false);
-- verify:
select porta_setup.verify_community(p_name => 'CI Setup Community', p_time_zone => 'Asia/Jerusalem');
select porta_setup.verify_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate A', p_active => true);
select porta_setup.verify_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate Spare', p_active => false);
select porta_setup.verify_gate_count(p_community => 'CI Setup Community', p_active => true, p_expected => 2);
