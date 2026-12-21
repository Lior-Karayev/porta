-- CI fixture (never run on the hosted project): a routine run. Creates a community with two gates and switches one off
-- and on again (another gate stays active, so every call is routine). Idempotent: a file that adds a gate and later
-- renames it is NOT (the second run would add the old name again), and the CI check would refuse it.
select porta_setup.create_community(p_name => 'CI Setup Community', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate A');
select porta_setup.add_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate Beta');
select porta_setup.set_gate_active(p_community => 'CI Setup Community', p_gate => 'CI Gate Beta', p_active => false);
select porta_setup.set_gate_active(p_community => 'CI Setup Community', p_gate => 'CI Gate Beta', p_active => true);
-- verify:
select porta_setup.verify_community(p_name => 'CI Setup Community', p_time_zone => 'Asia/Jerusalem');
select porta_setup.verify_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate A', p_active => true);
select porta_setup.verify_gate(p_community => 'CI Setup Community', p_gate => 'CI Gate Beta', p_active => true);
select porta_setup.verify_gate_count(p_community => 'CI Setup Community', p_active => true, p_expected => 2);
