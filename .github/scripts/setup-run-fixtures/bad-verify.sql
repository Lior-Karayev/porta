-- CI fixture: the verify block fails, so the whole run must roll back and write no ledger row.
select porta_setup.create_community(p_name => 'CI Rolled Back', p_time_zone => 'Asia/Jerusalem');
select porta_setup.add_gate(p_community => 'CI Rolled Back', p_gate => 'Never kept');
-- verify:
select porta_setup.verify_gate(p_community => 'CI Rolled Back', p_gate => 'Never kept', p_active => false);
