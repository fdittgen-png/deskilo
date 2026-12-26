-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3641 (1090): a business that gives sessions sets them up from the guide. While the sessions are on, six steps
-- apply: each step the server verifies is open until its table holds the evidence and ready once it does (the
-- services offered as sessions, a practitioner with weekly hours, a room, the timetable, an active pass while the
-- passes are on), and the rules are the owner's word. With the sessions off, none of them applies. Someone who does not
-- configure the business is refused with the permission code. Rolled back.
begin;
select plan(19);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003641' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
       'studio3641-'||n||'@example.test','',now(),now(),now() from generate_series(1, 2) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,feature_flags) values
 (pg_temp.u(101),'Studio','FR','EUR','Europe/Paris',pg_temp.u(1),'{"services":true,"sessions":true,"sessionPasses":true,"invoiceCreditNotes":true,"standaloneInvoicing":true}'),
 (pg_temp.u(102),'No sessions','FR','EUR','Europe/Paris',pg_temp.u(1),'{"services":true,"sessions":false}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,false,'active'),
 (pg_temp.u(203),pg_temp.u(102),pg_temp.u(1),true,true,'active');

create function pg_temp.state(p_ws int, p_step text) returns text language sql as $$
  select coalesce((select s->>'state' from jsonb_array_elements(public.workspace_setup_status(pg_temp.u(p_ws))->'steps') s
                    where s->>'step' = p_step), 'absent')
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- ── before: nothing set up ──
select is(pg_temp.state(101, 'session_services'), 'needs_configuration', 'services: none offered as a session yet');
select is(pg_temp.state(101, 'session_practitioners'), 'blocked', 'practitioners: they wait for the services');
select is(pg_temp.state(101, 'session_rooms'), 'needs_configuration', 'rooms: none yet');
select is(pg_temp.state(101, 'session_timetable'), 'blocked', 'timetable: it waits for the practitioners');
select is(pg_temp.state(101, 'session_passes'), 'blocked', 'passes: they wait for the services');
select is(pg_temp.state(101, 'session_rules'), 'blocked', 'rules: they wait for the services');

-- ── the evidence, row by row ──
insert into public.services(id,workspace_id,name,price_cents,duration_minutes,offered_as,usual_capacity,delivery) values
 (pg_temp.u(301),pg_temp.u(101),'Yoga',1500,60,'class',12,'on_site');
insert into public.services(workspace_id,name) values (pg_temp.u(101),'Coffee');
select is(pg_temp.state(101, 'session_services'), 'ready', 'services: a service offered as a class');

insert into public.session_practitioners(id,workspace_id,display_name) values (pg_temp.u(501),pg_temp.u(101),'Ana');
select is(pg_temp.state(101, 'session_practitioners'), 'needs_configuration', 'practitioners: one, but no hours yet');
insert into public.session_practitioner_hours(workspace_id,practitioner_id,weekday,starts,ends) values
 (pg_temp.u(101),pg_temp.u(501),1,'09:00','13:00');
select is(pg_temp.state(101, 'session_practitioners'), 'ready', 'practitioners: with weekly hours');

insert into public.session_rooms(id,workspace_id,name,kind,capacity) values (pg_temp.u(401),pg_temp.u(101),'Studio 1','yoga',12);
select is(pg_temp.state(101, 'session_rooms'), 'ready', 'rooms: one');
update public.session_rooms set retired_at = now() where id = pg_temp.u(401);
select is(pg_temp.state(101, 'session_rooms'), 'needs_configuration', 'rooms: a retired one counts for nothing');

update public.session_rooms set retired_at = null where id = pg_temp.u(401);
insert into public.session_practitioner_services(workspace_id,practitioner_id,service_id) values
 (pg_temp.u(101),pg_temp.u(501),pg_temp.u(301));
insert into public.sessions(workspace_id,service_id,practitioner_id,room_id,starts_at,ends_at,capacity,origin,state) values
 (pg_temp.u(101),pg_temp.u(301),pg_temp.u(501),pg_temp.u(401),now() - interval '2 days',now() - interval '2 days' + interval '1 hour',8,'single','scheduled');
select is(pg_temp.state(101, 'session_timetable'), 'needs_configuration', 'timetable: a past class is not a timetable');
insert into public.sessions(workspace_id,service_id,practitioner_id,room_id,starts_at,ends_at,capacity,origin,state) values
 (pg_temp.u(101),pg_temp.u(301),pg_temp.u(501),pg_temp.u(401),now() + interval '2 days',now() + interval '2 days' + interval '1 hour',8,'single','scheduled');
select is(pg_temp.state(101, 'session_timetable'), 'ready', 'timetable: a class ahead');

insert into public.session_entitlement_products(id,workspace_id,kind,name,sessions,validity_days,category_ids,price_minor,currency)
values (pg_temp.u(901),pg_temp.u(101),'session_pass','Ten classes',10,180,'{}',12000,'EUR');
select is(pg_temp.state(101, 'session_passes'), 'ready', 'passes: one on sale');

select is(pg_temp.state(101, 'session_rules'), 'needs_configuration', 'rules: the owner has not said they are done');
select lives_ok(format('select public.acknowledge_setup_step(%L, %L)', pg_temp.u(101), 'session_rules'),
          'the owner says the rules are done');
select is(pg_temp.state(101, 'session_rules'), 'ready', 'rules: done on the owner''s word');

-- ── the sessions off ──
select is(pg_temp.state(102, 'session_services'), 'not_applicable', 'a business without sessions has nothing to set up for them');

-- ── who may read ──
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select throws_ok(format('select public.workspace_setup_status(%L)', pg_temp.u(101)), 'DKN01', null,
                 'a plain member is refused with the permission code');

select * from finish();
rollback;
