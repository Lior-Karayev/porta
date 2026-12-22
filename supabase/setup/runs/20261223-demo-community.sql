-- Demo community for the hosted project (routine run: no make_administrator, no switching off a gate).
-- Creates the community 'Porta Demo' (Asia/Jerusalem) with two active gates. The demo administrator comes in a second file,
-- once the demo account exists. A second run changes nothing (every call reports "unchanged").
select porta_setup.create_community(p_name => 'Porta Demo', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'Porta Demo', p_gate => 'Main gate');
select porta_setup.add_gate(p_community => 'Porta Demo', p_gate => 'Parking gate');
select porta_setup.set_gate_active(p_community => 'Porta Demo', p_gate => 'Main gate', p_active => true);
select porta_setup.set_gate_active(p_community => 'Porta Demo', p_gate => 'Parking gate', p_active => true);
-- verify:
select porta_setup.verify_community(p_name => 'Porta Demo', p_time_zone => 'Asia/Jerusalem');
select porta_setup.verify_gate(p_community => 'Porta Demo', p_gate => 'Main gate', p_active => true);
select porta_setup.verify_gate(p_community => 'Porta Demo', p_gate => 'Parking gate', p_active => true);
select porta_setup.verify_gate_count(p_community => 'Porta Demo', p_active => true, p_expected => 2);
