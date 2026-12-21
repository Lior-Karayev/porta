-- CI fixture (never run on the hosted project): a privileged run. Makes an administrator and switches off the last
-- active gate of a community. The first needs porta_setup_admin; the second is marked for the workflow.
-- privileged: yes
select porta_setup.create_community(p_name => 'CI Setup Community Two', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'CI Setup Community Two', p_gate => 'Only gate');
select porta_setup.make_administrator(p_community => 'CI Setup Community Two', p_email => 'ci-admin@setup.test');
select porta_setup.set_gate_active(p_community => 'CI Setup Community Two', p_gate => 'Only gate', p_active => false);
-- verify:
select porta_setup.verify_gate(p_community => 'CI Setup Community Two', p_gate => 'Only gate', p_active => false);
select porta_setup.verify_member(p_community => 'CI Setup Community Two', p_email => 'ci-admin@setup.test', p_role => 'ADMIN', p_status => 'APPROVED');
