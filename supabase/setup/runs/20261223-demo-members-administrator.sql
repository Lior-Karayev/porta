-- Demo administrator for the community 'Porta Demo' (privileged run: make_administrator, so Lior approves).
-- The account signed up and confirmed its e-mail first. Lior decided that his alias is named in this public file.
-- A second run changes nothing (the call reports "unchanged" for a user who is already an approved administrator).
-- privileged: yes
select porta_setup.make_administrator(p_community => 'Porta Demo', p_email => 'wwwlior2003+porta-demo@gmail.com');
-- verify:
select porta_setup.verify_member(p_community => 'Porta Demo', p_email => 'wwwlior2003+porta-demo@gmail.com', p_role => 'ADMIN', p_status => 'APPROVED');
