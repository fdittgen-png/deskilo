-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 6 (1113): the setup guide says what a business that combines roles and uses of its spaces still has to
-- do. A member who teaches: the step waits for the teachers, is open until a teacher is linked to a member, and opens
-- again while a business asked for a teacher's link has not answered; once it has, it is ready. A class room shared
-- with coworking: open until a class room is a place of the floor plan, ready once one is, and open again when that
-- room is retired. A space rented out: open until an office or a level has a price by the half day or the day (a price
-- by the hour alone is not enough). A business without the places or without renting out has neither step. Rolled
-- back.
begin;
select plan(13);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004693' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
       'combined4690-'||n||'@example.test','',now(),now(),now() from generate_series(1, 2) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,feature_flags) values
 (pg_temp.u(101),'Studio and desks','FR','EUR','Europe/Paris',pg_temp.u(1),
  '{"services":true,"sessions":true,"placeBooking":true,"spaceRental":true}'),
 (pg_temp.u(102),'Classes only','FR','EUR','Europe/Paris',pg_temp.u(1),'{"services":true,"sessions":true,"placeBooking":false}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,false,'active'),
 (pg_temp.u(203),pg_temp.u(102),pg_temp.u(1),true,true,'active');
insert into public.levels(id,workspace_id,name) values (pg_temp.u(301),pg_temp.u(101),'Ground');
insert into public.offices(id,workspace_id,level_id,name,x,y,w,h) values
 (pg_temp.u(302),pg_temp.u(101),pg_temp.u(301),'Salle Lumière',0,0,10,10);

create function pg_temp.state(p_ws int, p_step text) returns text language sql as $$
  select coalesce((select s->>'state' from jsonb_array_elements(public.workspace_setup_status(pg_temp.u(p_ws))->'steps') s
                    where s->>'step' = p_step), 'absent')
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- ── a member who teaches ──
select is(pg_temp.state(101, 'shared_roles'), 'blocked', 'roles: the step waits for the teachers');
insert into public.services(id,workspace_id,name,price_cents,duration_minutes,offered_as,usual_capacity,delivery) values
 (pg_temp.u(401),pg_temp.u(101),'Yoga',1500,60,'class',12,'on_site');
insert into public.session_practitioners(id,workspace_id,display_name) values (pg_temp.u(501),pg_temp.u(101),'Inès');
insert into public.session_practitioner_hours(workspace_id,practitioner_id,weekday,starts,ends) values
 (pg_temp.u(101),pg_temp.u(501),2,'09:00','13:00');
select is(pg_temp.state(101, 'shared_roles'), 'needs_configuration', 'roles: no teacher is linked to a member yet');
-- the link as its command writes it (the rule refuses a signed-in caller who writes it by hand)
select set_config('request.jwt.claims', '', true);
update public.session_practitioners set member_id = pg_temp.u(202) where id = pg_temp.u(501);
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
select is(pg_temp.state(101, 'shared_roles'), 'ready', 'roles: the teacher is a member');
insert into public.party_links(id,workspace_id,subject_kind,practitioner_id,target_workspace_id,request_id) values
 (pg_temp.u(601),pg_temp.u(101),'teacher',pg_temp.u(501),pg_temp.u(102),pg_temp.u(602));
select is(pg_temp.state(101, 'shared_roles'), 'needs_configuration',
          'roles: the teacher''s own business was asked for a link and has not answered');
update public.party_links set state = 'confirmed', decided_at = now() where id = pg_temp.u(601);
select is(pg_temp.state(101, 'shared_roles'), 'ready', 'roles: that business said yes');

-- ── a class room shared with coworking ──
select is(pg_temp.state(101, 'shared_room'), 'needs_configuration', 'room: no class room is a place of the plan');
insert into public.session_rooms(id,workspace_id,name,capacity,place_kind,place_id) values
 (pg_temp.u(701),pg_temp.u(101),'Studio Lumière',12,'office',pg_temp.u(302));
select is(pg_temp.state(101, 'shared_room'), 'ready', 'room: the class room is the office');
update public.session_rooms set retired_at = now() where id = pg_temp.u(701);
select is(pg_temp.state(101, 'shared_room'), 'needs_configuration', 'room: a retired one counts for nothing');

-- ── a space rented out ──
select is(pg_temp.state(101, 'space_rental'), 'needs_configuration', 'rental: no price yet');
insert into public.space_rental_fees(workspace_id,office_id,unit,fee_cents) values (pg_temp.u(101),pg_temp.u(302),'hour',2500);
select is(pg_temp.state(101, 'space_rental'), 'needs_configuration', 'rental: a price by the hour alone is not enough');
insert into public.space_rental_fees(workspace_id,office_id,unit,fee_cents) values (pg_temp.u(101),pg_temp.u(302),'day',16000);
select is(pg_temp.state(101, 'space_rental'), 'ready', 'rental: the office has its day price');

-- ── without the places, without renting out ──
select is(pg_temp.state(102, 'shared_room'), 'not_applicable', 'a business without the places shares no room');
select is(pg_temp.state(102, 'space_rental'), 'not_applicable', 'nor does it rent out a space');

select * from finish();
rollback;
