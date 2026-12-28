-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- How the places of a lease are used in a week, and what stands on them when they are no longer the business's.
--
-- The plan of business A, written by hand:
--   Main house (the default site)   Ground floor (says no site)   Studio: Long table: Seat 1; Shared room (booked as a whole);
--                                                                 Store with a parking bay; Cellar and Vault
--   Annex                           First floor                   Attic: Attic table: Seat 9
--                                   Second floor                  Room K, Room L
-- Class rooms: Yoga hall on the Studio (and the retired Old hall), Loft on the Attic, K hall on Room K.
-- Every lease starts in 2031, so that a notice is never past on the day the test runs. Real roles; the sessions and bookings are
-- written directly. Times are Europe/Paris, where the clock changes on 30 March 2031.
--   A one week   B in and around a place   C functions that are off   D an end, asked for and given   E taken over
--   F a saved lease   G who reads, and what is not said   H a site and a room in it   I a floor comes to another site
--   J the default site, in business B
-- Barn and Depot are sites for H and I; Hayloft (with the Nook) stands in the Barn; Mezzanine, Terrace (with the Gallery), Balcony
-- and Garret say no site.
-- Rolled back.
begin;
select plan(97);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005404' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.a() returns uuid language sql stable as $$ select current_setting('t.a')::uuid $$;
-- the plan by name: the id of a place of business A
create function pg_temp.at(p_name text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-9000-00005404' || lpad((array_position(array['Annex', 'Ground floor', 'First floor', 'Second floor',
    'Studio', 'Shared room', 'Store', 'Cellar', 'Vault', 'Attic', 'Room K', 'Room L', 'Long table', 'Attic table', 'Seat 1', 'Seat 9', 'Bay table', 'Bay',
    'Barn', 'Depot', 'Hayloft', 'Mezzanine', 'Terrace', 'Balcony', 'Garret', 'Nook', 'Gallery', 'Wing', 'Wing floor', 'Loose floor'],
    p_name))::text, 4, '0'))::uuid;
$$;
-- p_sql as user n: its answer, or the refusal as {code, error, detail}
create function pg_temp.run_as(n int, p_sql text) returns jsonb language plpgsql as $$
declare
  v jsonb;
  v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := jsonb_build_object('code', sqlstate, 'error', sqlerrm, 'detail', case when v_detail like '{%' then v_detail::jsonb end);
  end;
  execute 'reset role';
  return v;
end;
$$;
-- one entry of the list a lease is saved with
create function pg_temp.p(p_kind text, p_name text, p_from date default null, p_to date default null) returns jsonb language sql stable as $$
  select jsonb_strip_nulls(jsonb_build_object('kind', p_kind, 'id', pg_temp.at(p_name), 'from', p_from, 'to', p_to));
$$;
create function pg_temp.save(p_lease text, p_rev int, p_payload jsonb, p_req int) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.save_premises_lease_v1(%L, %L, %s, %L::jsonb, %L)', pg_temp.a(), p_lease, p_rev,
    p_payload, pg_temp.u(5000 + p_req)));
$$;
-- a new draft of the owner from 1 January 2031
create function pg_temp.draft(p_premises text, p_req int, variadic p_places jsonb[]) returns jsonb language sql as $$
  select pg_temp.save(null, 0, jsonb_build_object('supplier_id', pg_temp.u(91), 'premises', p_premises, 'starts_on', '2031-01-01',
    'places', to_jsonb(p_places)), p_req);
$$;
-- the first rent of a draft, which makes it active
create function pg_temp.activate(p_lease jsonb, p_req int) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.add_lease_term_v1(%L, %L, %s, %L, %L, 123457, 1, %L, %L)', pg_temp.a(),
    p_lease ->> 'id', p_lease ->> 'revision', 'rent', '', p_lease ->> 'starts_on', pg_temp.u(5000 + p_req)));
$$;
create function pg_temp.notice(p_lease jsonb, p_end date, p_req int) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.give_lease_notice_v1(%L, %L, %s, %L, %L, %L, %L)', pg_temp.a(),
    p_lease ->> 'id', p_lease ->> 'revision', p_lease ->> 'starts_on', p_end, 'moving out', pg_temp.u(5000 + p_req)));
$$;
create function pg_temp.use(n int, p_lease jsonb, p_on date default null) returns jsonb language sql as $$
  select pg_temp.run_as(n, format('select public.lease_places_use_v1(%L, %L, %L)', pg_temp.a(), p_lease ->> 'id', p_on));
$$;
-- one place of a week by its name
create function pg_temp.place(p_use jsonb, p_name text) returns jsonb language sql immutable as $$
  select x.e from jsonb_array_elements(p_use -> 'places') x(e) where x.e ->> 'name' = p_name;
$$;
-- the entries of a list as the business reads them: what, where and when by its clock
create function pg_temp.said(p_list jsonb) returns text language sql stable as $$
  select coalesce(string_agg(concat_ws(' ', x.e ->> 'title', x.e ->> 'place',
      to_char((x.e ->> 'starts_at')::timestamptz at time zone 'Europe/Paris', 'DD.MM HH24:MI')), ', ' order by x.i), '-')
    from jsonb_array_elements(p_list) with ordinality x(e, i);
$$;
-- the three totals of an after list
create function pg_temp.totals(p_after jsonb) returns text language sql immutable as $$
  select concat_ws(' ', p_after ->> 'classes_total', p_after ->> 'bookings_total', p_after ->> 'weekly_total');
$$;
-- a class in a class room, and a booking of a place by the plain member
create function pg_temp.class(p_room int, p_from timestamptz, p_minutes int default 60, p_state text default 'scheduled') returns void language sql as $$
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(p_room), p_from, p_from + make_interval(mins => p_minutes), 8, 'single', p_state);
$$;
create function pg_temp.book(p_kind text, p_name text, p_from timestamptz, p_minutes int default 60, p_status text default 'reserved',
                             p_member int default 202) returns void language sql as $$
  insert into public.reservations (workspace_id, member_id, seat_id, office_id, level_id, starts_at, ends_at, status)
  values (pg_temp.a(), pg_temp.u(p_member), case when p_kind = 'seat' then pg_temp.at(p_name) end, case when p_kind = 'office' then pg_temp.at(p_name) end,
          case when p_kind = 'level' then pg_temp.at(p_name) end, p_from, p_from + make_interval(mins => p_minutes), p_status);
$$;
create function pg_temp.flags(p_flags jsonb) returns void language sql as $$
  update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || p_flags where id = pg_temp.a();
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@lease-use.test', '', now(), now(), now()
  from generate_series(1, 6) i;
-- 1 owner of A, 2 plain member, 4 admin (reads the finances, has no right to the lease), 5 owner of B,
-- 6 a member who may only change the sites and the plan
do $do$
begin
  perform set_config('t.a', pg_temp.run_as(1, $q$ select to_jsonb(public.create_workspace('Use A', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)) $q$) #>> '{}', true);
  perform set_config('t.b', pg_temp.run_as(5, $q$ select to_jsonb(public.create_workspace('Use B', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)) $q$) #>> '{}', true);
end $do$;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb)
  || '{"supplyExpenses": true, "scheduledExpenses": true, "premisesLease": true, "services": true, "sessions": true, "placeBooking": true,
       "levelBooking": true, "parking": true, "multiSite": true, "customRoles": true}' where id in (pg_temp.a(), current_setting('t.b')::uuid);
insert into public.members (id, workspace_id, user_id, managed_name, is_owner, is_admin, status, subscription_pct, joined_at) values
  (pg_temp.u(202), pg_temp.a(), pg_temp.u(2), 'Mia Martin', false, false, 'active', 100, '2026-01-01'),
  (pg_temp.u(204), pg_temp.a(), pg_temp.u(4), 'Theo Petit', false, true, 'active', 100, '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
  (pg_temp.u(91), pg_temp.a(), '1', 'SCI Les Halles', 'active');
update public.sites set name = 'Main house' where workspace_id = pg_temp.a() and is_default;
insert into public.sites (id, workspace_id, name, sort_order) values (pg_temp.at('Annex'), pg_temp.a(), 'Annex', 5);
insert into public.levels (id, workspace_id, name, sort_order, site_id) values
  (pg_temp.at('Ground floor'), pg_temp.a(), 'Ground floor', 50, null),
  (pg_temp.at('First floor'), pg_temp.a(), 'First floor', 60, pg_temp.at('Annex')),
  (pg_temp.at('Second floor'), pg_temp.a(), 'Second floor', 70, pg_temp.at('Annex'));
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h, bookable_as_whole, area_kind) values
  (pg_temp.at('Studio'), pg_temp.a(), pg_temp.at('Ground floor'), 'Studio', 0, 0, 40, 40, false, 'workspace'),
  (pg_temp.at('Shared room'), pg_temp.a(), pg_temp.at('Ground floor'), 'Shared room', 0, 60, 40, 40, true, 'workspace'),
  (pg_temp.at('Store'), pg_temp.a(), pg_temp.at('Ground floor'), 'Store', 0, 120, 40, 40, false, 'parking'),
  (pg_temp.at('Cellar'), pg_temp.a(), pg_temp.at('Ground floor'), 'Cellar', 0, 180, 40, 40, false, 'workspace'),
  (pg_temp.at('Vault'), pg_temp.a(), pg_temp.at('Ground floor'), 'Vault', 0, 240, 40, 40, false, 'workspace'),
  (pg_temp.at('Attic'), pg_temp.a(), pg_temp.at('First floor'), 'Attic', 0, 0, 40, 40, false, 'workspace'),
  (pg_temp.at('Room K'), pg_temp.a(), pg_temp.at('Second floor'), 'Room K', 0, 0, 40, 40, false, 'workspace'),
  (pg_temp.at('Room L'), pg_temp.a(), pg_temp.at('Second floor'), 'Room L', 0, 60, 40, 40, false, 'workspace');
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.at('Long table'), pg_temp.a(), pg_temp.at('Studio'), 'Long table', 0, 0, 20, 10),
  (pg_temp.at('Attic table'), pg_temp.a(), pg_temp.at('Attic'), 'Attic table', 0, 0, 20, 10),
  (pg_temp.at('Bay table'), pg_temp.a(), pg_temp.at('Store'), 'Bay table', 0, 0, 20, 10);
insert into public.seats (id, workspace_id, desk_id, name, x, y, resource_kind, parking_kind) values
  (pg_temp.at('Seat 1'), pg_temp.a(), pg_temp.at('Long table'), 'Seat 1', 0, 0, 'seat', null),
  (pg_temp.at('Seat 9'), pg_temp.a(), pg_temp.at('Attic table'), 'Seat 9', 0, 0, 'seat', null),
  (pg_temp.at('Bay'), pg_temp.a(), pg_temp.at('Bay table'), 'Bay', 0, 0, 'parking', 'standard');
do $do$ begin perform pg_temp.flags('{"parking": false}'); end $do$;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.a(), 'Yoga', 1599, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(402), pg_temp.a(), 'Ana Blanche');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.a(), pg_temp.u(402), pg_temp.u(401));
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id, retired_at) values
  (pg_temp.u(501), pg_temp.a(), 'Yoga hall', 12, 'office', pg_temp.at('Studio'), null),
  (pg_temp.u(502), pg_temp.a(), 'Loft', 12, 'office', pg_temp.at('Attic'), null),
  (pg_temp.u(503), pg_temp.a(), 'K hall', 12, 'office', pg_temp.at('Room K'), null),
  (pg_temp.u(504), pg_temp.a(), 'Old hall', 12, 'office', pg_temp.at('Studio'), now());
do $do$
begin
  -- the week in which the clock changes
  perform pg_temp.class(501, '2031-03-25 10:00+01');
  perform pg_temp.class(501, '2031-03-27 10:00+01');
  perform pg_temp.class(501, '2031-03-28 10:00+01', 60, 'cancelled');
  perform pg_temp.class(501, '2031-03-30 23:30+02');
  perform pg_temp.class(501, '2031-03-31 00:45+02');
  perform pg_temp.book('office', 'Shared room', '2031-03-23 23:00+01');
  perform pg_temp.book('office', 'Shared room', '2031-03-24 00:00+01');
  -- around 30 June, the day the first lease ends
  perform pg_temp.class(501, '2031-06-30 10:00+02');
  perform pg_temp.class(501, '2031-06-30 23:30+02');
  perform pg_temp.class(501, '2031-07-01 10:00+02');
  perform pg_temp.class(501, '2031-07-02 10:00+02', 60, 'cancelled');
  perform pg_temp.book('seat', 'Seat 1', '2031-06-30 12:00+02');
  perform pg_temp.book('office', 'Shared room', '2031-06-30 20:00+02', 240);
  perform pg_temp.book('office', 'Store', '2031-06-30 22:00+02', 180, 'reserved', 204);
  perform pg_temp.book('seat', 'Seat 1', '2031-07-01 12:00+02');
  perform pg_temp.book('seat', 'Seat 1', '2031-07-03 12:00+02', 60, 'cancelled');
  perform pg_temp.book('level', 'Ground floor', '2031-07-06 08:00+02', 600);
  perform pg_temp.book('seat', 'Seat 9', '2031-07-02 09:00+02');
end $do$;
insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, state_reason, cancelled_at, note,
                                              starts_at, ends_at, occupied) values
  (pg_temp.a(), pg_temp.u(501), pg_temp.u(402), 'own_work', 'requested', null, null, 'after the knee', '2031-07-07 10:00+02', '2031-07-07 12:00+02',
   tstzrange('2031-07-07 10:00+02', '2031-07-07 12:00+02', '[)')),
  (pg_temp.a(), pg_temp.u(501), pg_temp.u(402), 'own_work', 'cancelled', 'cancelled', now(), null, '2031-07-08 10:00+02', '2031-07-08 12:00+02',
   tstzrange('2031-07-08 10:00+02', '2031-07-08 12:00+02', '[)'));

-- ── A: one week ────────────────────────────────────────────────────────
select set_config('t.w', pg_temp.draft('Week', 1, pg_temp.p('office', 'Studio', '2031-03-27'), pg_temp.p('office', 'Shared room'),
  pg_temp.p('office', 'Store'), pg_temp.p('office', 'Attic', '2031-01-01', '2031-03-23'), pg_temp.p('office', 'Vault', '2031-03-31'))::text, true);
select set_config('t.use', pg_temp.use(1, current_setting('t.w')::jsonb, '2031-03-30')::text, true);
select is(concat_ws(' ', current_setting('t.use')::jsonb ->> 'from', current_setting('t.use')::jsonb ->> 'to'), '2031-03-24 2031-03-30',
  'A: the week of a Sunday begins on the Monday before it');
select is(pg_temp.use(1, current_setting('t.w')::jsonb, '2031-03-24'), current_setting('t.use')::jsonb, 'A: and is that of its Monday');
select is(jsonb_path_query_array(current_setting('t.use')::jsonb, '$.places[*].name'), '["Studio", "Shared room", "Store"]'::jsonb,
  'A: the places covered on a day of the week, in the order of the plan; one that ended the day before and one from the day after are not');
select is(pg_temp.place(current_setting('t.use')::jsonb, 'Studio') - '{classes,bookings,classes_total,bookings_total,bookable,rooms,unused}'::text[],
  jsonb_build_object('kind', 'office', 'id', pg_temp.at('Studio'), 'name', 'Studio', 'path', jsonb_build_array('Main house', 'Ground floor', 'Studio'),
  'from', '2031-03-27', 'to', null), 'A: a place says itself as the lease does');
select is(pg_temp.said(pg_temp.place(current_setting('t.use')::jsonb, 'Studio') -> 'classes'), 'Yoga Studio 27.03 10:00, Yoga Studio 30.03 23:30',
  'A: covered from Thursday, the class of Tuesday does not count; Sunday ends at midnight by the summer clock');
select is(pg_temp.place(current_setting('t.use')::jsonb, 'Studio') #> '{classes,0}', jsonb_build_object('title', 'Yoga', 'room', 'Yoga hall',
  'kind', 'office', 'place', 'Studio', 'starts_at', '2031-03-27 10:00+01'::timestamptz, 'ends_at', '2031-03-27 11:00+01'::timestamptz),
  'A: a class says its title, its room, its place and its time, and nothing else');
select is(pg_temp.place(current_setting('t.use')::jsonb, 'Studio') -> 'classes_total', '2'::jsonb, 'A: and they are counted');
select is(pg_temp.place(current_setting('t.use')::jsonb, 'Studio') -> 'rooms', '["Yoga hall"]'::jsonb, 'A: the class room on it is named, a retired one is not');
select is(pg_temp.place(current_setting('t.use')::jsonb, 'Shared room') -> 'bookings', jsonb_build_array(jsonb_build_object('kind', 'office',
  'place', 'Shared room', 'starts_at', '2031-03-24 00:00+01'::timestamptz, 'ends_at', '2031-03-24 01:00+01'::timestamptz)),
  'A: Monday begins at midnight by the winter clock; a booking says its place and its time, and nothing else');
select is(jsonb_path_query_array(current_setting('t.use')::jsonb, '$.places[*].bookable'), '[true, true, false]'::jsonb,
  'A: a room with a seat and a room booked as a whole can be booked, a store with a parking bay cannot while parking is off');
select is(jsonb_path_query_array(current_setting('t.use')::jsonb, '$.places[*].unused'), '[false, false, true]'::jsonb, 'A: only the store stood empty');
select is(pg_temp.use(1, current_setting('t.w')::jsonb) ->> 'from', date_trunc('week', now() at time zone 'Europe/Paris')::date::text,
  'A: without a day it is the week of today');
select is(current_setting('t.use')::jsonb -> 'after', '{"classes": [], "bookings": [], "weekly": [], "classes_total": 0, "bookings_total": 0,
  "weekly_total": 0}'::jsonb, 'A: a draft has no place yet, so nothing ends with it');

-- ── B: in and around a place ───────────────────────────────────────────
select set_config('t.floor', pg_temp.draft('Floor', 10, pg_temp.p('level', 'First floor'))::text, true);
select is(pg_temp.said(pg_temp.use(1, current_setting('t.floor')::jsonb, '2031-07-02') #> '{places,0,bookings}'), 'Seat 9 02.07 09:00',
  'B: the booking of a seat meets the floor');
select set_config('t.site', pg_temp.draft('Site', 11, pg_temp.p('site', 'Annex'))::text, true);
select set_config('t.use', pg_temp.use(1, current_setting('t.site')::jsonb, '2031-07-02')::text, true);
select is(pg_temp.said(current_setting('t.use')::jsonb #> '{places,0,bookings}'), 'Seat 9 02.07 09:00', 'B: and the site');
select is(current_setting('t.use')::jsonb #> '{places,0,rooms}', '["K hall", "Loft"]'::jsonb, 'B: the class rooms of a site are those of its floors');
select is(current_setting('t.use')::jsonb #> '{places,0,bookable}', 'true'::jsonb, 'B: a site can be booked when a seat in it can');
select set_config('t.seat', pg_temp.draft('Seat', 12, pg_temp.p('seat', 'Seat 1'))::text, true);
select set_config('t.use', pg_temp.use(1, current_setting('t.seat')::jsonb, '2031-07-02')::text, true);
select is(pg_temp.said(current_setting('t.use')::jsonb #> '{places,0,bookings}'), 'Seat 1 30.06 12:00, Seat 1 01.07 12:00, Ground floor 06.07 08:00',
  'B: the booking of the whole floor meets a seat on it, a cancelled one does not');
select is(pg_temp.said(current_setting('t.use')::jsonb #> '{places,0,classes}'), 'Yoga Studio 30.06 10:00, Yoga Studio 30.06 23:30, Yoga Studio 01.07 10:00',
  'B: so do the classes of the room around it, a cancelled one does not');
select is(current_setting('t.use')::jsonb #> '{places,0,rooms}', '[]'::jsonb, 'B: but no class room stands on a seat');

-- ── C: functions that are off ──────────────────────────────────────────
do $do$ begin perform pg_temp.flags('{"levelBooking": false}'); end $do$;
select is(jsonb_path_query_array(pg_temp.use(1, current_setting('t.w')::jsonb, '2031-03-30'), '$.places[*].bookable'), '[true, false, false]'::jsonb,
  'C: without the booking of whole places only the room with a seat can be booked');
do $do$ begin perform pg_temp.flags('{"parking": true}'); end $do$;
select is(jsonb_path_query_array(pg_temp.use(1, current_setting('t.w')::jsonb, '2031-03-30'), '$.places[*].bookable'), '[true, false, true]'::jsonb,
  'C: a parking bay counts once parking is on');
do $do$ begin perform pg_temp.flags('{"levelBooking": true, "parking": false, "placeBooking": false}'); end $do$;
select set_config('t.use', pg_temp.use(1, current_setting('t.w')::jsonb, '2031-03-30')::text, true);
select is(jsonb_path_query_array(current_setting('t.use')::jsonb, '$.places[*].bookable'), '[false, false, false]'::jsonb, 'C: nothing can when places are not booked');
select is(jsonb_path_query_array(current_setting('t.use')::jsonb, '$.places[*].bookings_total'), '[0, 0, 0]'::jsonb, 'C: and no booking is listed');
do $do$ begin perform pg_temp.flags('{"placeBooking": true, "sessions": false}'); end $do$;
select set_config('t.use', pg_temp.use(1, current_setting('t.w')::jsonb, '2031-03-30')::text, true);
select is(jsonb_path_query_array(current_setting('t.use')::jsonb, '$.places[*].classes_total'), '[0, 0, 0]'::jsonb, 'C: without classes none is listed');
select is(pg_temp.place(current_setting('t.use')::jsonb, 'Studio') -> 'rooms', '[]'::jsonb, 'C: nor a class room');
do $do$ begin perform pg_temp.flags('{"premisesLease": false}'); end $do$;
select ok(pg_temp.use(1, current_setting('t.w')::jsonb) ->> 'error' like '%switched off%', 'C: without the lease nothing is answered');
do $do$ begin perform pg_temp.flags('{"premisesLease": true, "sessions": true}'); end $do$;

-- ── D: an end, asked for and given ─────────────────────────────────────
insert into public.closure_days (workspace_id, day) values (pg_temp.a(), '2031-07-05');
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values (pg_temp.u(601), pg_temp.a(), pg_temp.u(401), 'Course', 2);
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday, starts_local,
                                              duration_minutes, capacity, valid_from, valid_until, retired_at) values
  (pg_temp.u(701), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), null, 1, '18:00', 60, 8, '2031-01-06', null, null),
  (pg_temp.u(702), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), null, 2, '18:00', 60, 8, '2031-01-06', '2031-06-30', null),
  (pg_temp.u(703), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), null, 3, '18:00', 60, 8, '2031-01-06', null, now()),
  (pg_temp.u(704), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), null, 4, '18:00', 60, 8, '2031-01-06', '2031-07-03', null),
  (pg_temp.u(705), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), pg_temp.u(601), 5, '18:00', 60, 8, '2031-06-06', null, null),
  (pg_temp.u(706), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(501), null, 6, '18:00', 60, 8, '2031-01-06', '2031-07-12', null),
  (pg_temp.u(707), pg_temp.a(), pg_temp.u(401), pg_temp.u(402), pg_temp.u(502), null, 7, '18:00', 60, 8, '2031-01-06', null, null);
insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind) values
  (pg_temp.a(), pg_temp.u(704), '2031-07-03', 'cancelled');
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate) values (pg_temp.a(), 'lease_change', 1, true);
select set_config('t.one', pg_temp.activate(pg_temp.draft('Rue Haute', 20, pg_temp.p('office', 'Studio'), pg_temp.p('office', 'Shared room'),
  pg_temp.p('office', 'Store')), 21)::text, true);
select is(pg_temp.totals(pg_temp.use(1, current_setting('t.one')::jsonb) -> 'after'), '0 0 0', 'D: nothing ends with a lease without an end');
select set_config('t.held', pg_temp.notice(current_setting('t.one')::jsonb, '2031-06-30', 22)::text, true);
select is(current_setting('t.held')::jsonb ->> 'pending', 'true', 'D: the notice is held for a decision');
select is(pg_temp.said(current_setting('t.held')::jsonb #> '{after,classes}'), 'Yoga Studio 30.06 23:30, Yoga Studio 01.07 10:00',
  'D: the class over the midnight of the last day and the one of the day after; not one on the last day, nor a cancelled one');
select is(pg_temp.said(current_setting('t.held')::jsonb #> '{after,bookings}'), 'Store 30.06 22:00, Seat 1 01.07 12:00, Ground floor 06.07 08:00, Studio 07.07 10:00',
  'D: the same for the bookings, one of the whole floor and one of the class room included; one until midnight is not listed');
select is(current_setting('t.held')::jsonb #> '{after,weekly}', jsonb_build_array(
    jsonb_build_object('title', 'Yoga', 'room', 'Yoga hall', 'kind', 'office', 'place', 'Studio', 'weekday', 1, 'time', '18:00', 'from', '2031-07-07'),
    jsonb_build_object('title', 'Yoga', 'room', 'Yoga hall', 'kind', 'office', 'place', 'Studio', 'weekday', 6, 'time', '18:00', 'from', '2031-07-12')),
  'D: a weekly class without a session after the end is listed once; one that is over, retired, called off or a whole course is not');
select is(pg_temp.totals(current_setting('t.held')::jsonb -> 'after'), '2 4 2', 'D: and all are counted');
select is((select status || ' ' || revision || ' ' || coalesce(effective_end::text, '-') from public.premises_leases
  where id = (current_setting('t.one')::jsonb ->> 'id')::uuid), 'active 2 -', 'D: readback: the lease runs on as it was');
select ok(not (select payload ? 'after' from public.events where id = (current_setting('t.held')::jsonb ->> 'event_id')::uuid),
  'D: the notice that waits does not carry the list');
select is(pg_temp.notice(current_setting('t.one')::jsonb, '2031-06-30', 22), current_setting('t.held')::jsonb, 'D: the same request again answers the same');
delete from public.validation_policies where workspace_id = pg_temp.a() and event_type = 'lease_change';
select set_config('t.given', pg_temp.notice(current_setting('t.one')::jsonb, '2031-06-30', 23)::text, true);
select is(current_setting('t.given')::jsonb ->> 'status', 'notice_given', 'D: without a decision to wait for the notice is given');
select is(current_setting('t.given')::jsonb -> 'after', current_setting('t.held')::jsonb -> 'after', 'D: and answers the same lists');
select is(pg_temp.use(1, current_setting('t.one')::jsonb) -> 'after', current_setting('t.held')::jsonb -> 'after', 'D: which can be read again at any time');
select is(pg_temp.said(pg_temp.place(pg_temp.use(1, current_setting('t.one')::jsonb, '2031-07-02'), 'Studio') -> 'classes'),
  'Yoga Studio 30.06 10:00, Yoga Studio 30.06 23:30', 'D: of the week in which it ends only the days until then count');
select is(pg_temp.use(1, current_setting('t.one')::jsonb, '2031-07-08') -> 'places', '[]'::jsonb, 'D: the week after has no place');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.a() and state = 'scheduled'), 7, 'D: no class was cancelled');
select is((select count(*)::int from public.reservations where workspace_id = pg_temp.a() and status = 'reserved'), 8, 'D: nor a booking');
select set_config('t.r', pg_temp.notice(current_setting('t.given')::jsonb, '2031-06-30', 24)::text, true);
select is(concat_ws(' ', current_setting('t.r')::jsonb ->> 'error', current_setting('t.r')::jsonb #>> '{detail,reason}'),
  'only an active lease is terminated not_active', 'D: a second notice is refused');
do $do$
begin
  perform pg_temp.book('office', 'Vault', '2031-07-15 10:00+02');
  perform pg_temp.book('office', 'Vault', '2031-10-05 10:00+02');
end $do$;
select is(pg_temp.said(pg_temp.notice(pg_temp.activate(pg_temp.draft('Later on', 25, pg_temp.p('office', 'Vault', '2031-10-01')), 26), '2031-05-31', 27)
  #> '{after,bookings}'), 'Vault 05.10 10:00', 'D: a place whose time had not come is missing from the day it was to come');

-- ── E: taken over ──────────────────────────────────────────────────────
do $do$
begin
  perform pg_temp.class(502, '2031-04-10 10:00+02');
  perform pg_temp.book('office', 'Cellar', '2031-04-10 12:00+02');
  perform pg_temp.book('office', 'Cellar', '2031-04-30 22:00+02', 180);
end $do$;
select set_config('t.two', pg_temp.activate(pg_temp.draft('In turns', 30, pg_temp.p('office', 'Attic', '2031-01-01', '2031-03-31'),
  pg_temp.p('level', 'First floor', '2031-04-01'), pg_temp.p('office', 'Cellar', '2031-01-01', '2031-03-31')), 31)::text, true);
select set_config('t.use', pg_temp.use(1, current_setting('t.two')::jsonb)::text, true);
select is(pg_temp.totals(current_setting('t.use')::jsonb -> 'after'), '0 3 0', 'E: a room whose floor is taken in the day after loses no class, nor a weekly one');
select is(pg_temp.said(current_setting('t.use')::jsonb #> '{after,bookings}'), 'Cellar 10.04 12:00, Cellar 30.04 22:00, Ground floor 06.07 08:00',
  'E: a room nobody takes over loses its bookings, one of its whole floor with them');
select set_config('t.three', pg_temp.draft('Next', 32, pg_temp.p('office', 'Cellar', '2031-04-01', '2031-04-30'))::text, true);
select is(pg_temp.use(1, current_setting('t.two')::jsonb) -> 'after', current_setting('t.use')::jsonb -> 'after', 'E: a draft takes nothing over');
select is(pg_temp.activate(current_setting('t.three')::jsonb, 33) ->> 'status', 'active', 'E: the next lease runs');
select is(pg_temp.said(pg_temp.use(1, current_setting('t.two')::jsonb) #> '{after,bookings}'), 'Cellar 30.04 22:00, Ground floor 06.07 08:00',
  'E: it keeps what lies in its days, and not what goes on after its last one');

-- ── F: a saved lease ───────────────────────────────────────────────────
do $do$
begin
  perform pg_temp.class(503, '2024-05-06 10:00+02');
  perform pg_temp.class(503, '2031-09-10 10:00+02');
  perform pg_temp.book('office', 'Room L', '2032-01-01 10:00+01'::timestamptz + make_interval(days => i)) from generate_series(0, 59) i;
end $do$;
select set_config('t.s', pg_temp.activate(pg_temp.draft('Upstairs', 40, pg_temp.p('office', 'Room K'), pg_temp.p('office', 'Room L')), 41)::text, true);
select set_config('t.s', pg_temp.save(current_setting('t.s')::jsonb ->> 'id', 2, '{"notice_months": 3}', 42)::text, true);
select ok(current_setting('t.s')::jsonb ->> 'revision' = '3' and not current_setting('t.s')::jsonb ? 'after', 'F: a lease saved with its places as they were says nothing');
select set_config('t.s', pg_temp.save(current_setting('t.s')::jsonb ->> 'id', 3, jsonb_build_object('places', jsonb_build_array(pg_temp.p('office', 'Room L'))), 43)::text, true);
select is(pg_temp.said(current_setting('t.s')::jsonb #> '{after,classes}'), 'Yoga Room K 10.09 10:00', 'F: a room that leaves a running lease: its classes, not one that is over');
select is(pg_temp.totals(current_setting('t.s')::jsonb -> 'after'), '1 0 0', 'F: and nothing of the room that stays');
select is(pg_temp.save(current_setting('t.s')::jsonb ->> 'id', 3, jsonb_build_object('places', jsonb_build_array(pg_temp.p('office', 'Room L'))), 43),
  current_setting('t.s')::jsonb, 'F: the same request again answers the same');
select set_config('t.s', pg_temp.save(current_setting('t.s')::jsonb ->> 'id', 4, jsonb_build_object('places', jsonb_build_array(pg_temp.p('level', 'Second floor'))), 44)::text, true);
select is(pg_temp.totals(current_setting('t.s')::jsonb -> 'after'), '0 0 0', 'F: a room that leaves because its floor is taken in loses nothing');
select set_config('t.s', pg_temp.save(current_setting('t.s')::jsonb ->> 'id', 5, jsonb_build_object('places',
  jsonb_build_array(pg_temp.p('level', 'Second floor', null, '2031-08-31'))), 45)::text, true);
select is(pg_temp.said(current_setting('t.s')::jsonb #> '{after,classes}'), 'Yoga Room K 10.09 10:00', 'F: a floor given back from a day on');
select is(concat_ws(' ', jsonb_array_length(current_setting('t.s')::jsonb #> '{after,bookings}'), current_setting('t.s')::jsonb #>> '{after,bookings,49,starts_at}',
  current_setting('t.s')::jsonb #>> '{after,bookings_total}'), concat_ws(' ', 50, to_jsonb('2032-02-19 10:00+01'::timestamptz) #>> '{}', 60),
  'F: a list holds the first fifty by time, its total counts all');
select set_config('t.w', pg_temp.save(current_setting('t.w')::jsonb ->> 'id', 1, '{"places": []}', 46)::text, true);
select ok(current_setting('t.w')::jsonb ->> 'revision' = '2' and not current_setting('t.w')::jsonb ? 'after', 'F: a draft that gives its places back says nothing');

-- ── G: who reads, and what is not said ─────────────────────────────────
select ok(pg_temp.use(2, current_setting('t.one')::jsonb) ->> 'error' like '%may not read the lease%', 'G: a member without the two rights is refused');
select is(pg_temp.use(4, current_setting('t.one')::jsonb), pg_temp.use(1, current_setting('t.one')::jsonb), 'G: who sees the finances reads the same as the owner');
select ok(pg_temp.use(5, current_setting('t.one')::jsonb) ->> 'error' like '%not an active member%', 'G: somebody of another business is refused');
select is(pg_temp.run_as(5, format('select public.lease_places_use_v1(%L, %L, null)', current_setting('t.b'), current_setting('t.one')::jsonb ->> 'id'))
  #>> '{detail,reason}', 'unknown', 'G: also when they ask for it as one of their own');
select is(pg_temp.use(1, jsonb_build_object('id', pg_temp.u(77))) #>> '{detail,reason}', 'unknown', 'G: a lease that does not exist');
select is(pg_temp.run_as(1, format('select public.lease_after_json(l) from public.premises_leases l where l.workspace_id = %L limit 1', pg_temp.a())) ->> 'code', '42501',
  'G: what the function works with is called by nobody');
select set_config('t.text', pg_temp.use(1, current_setting('t.one')::jsonb, '2031-06-30')::text || (current_setting('t.held')::jsonb -> 'after')::text, true);
select ok(current_setting('t.text') like '%Seat 1%' and current_setting('t.text') like '%Yoga%', 'G: the answer names places and classes');
select is((select count(*)::int from public.members m where m.workspace_id = pg_temp.a() and current_setting('t.text') like '%' || m.id || '%'), 0, 'G: no member');
select is((select count(*)::int from unnest(array['Mia Martin', 'Theo Petit', 'Ana Blanche', pg_temp.u(402)::text, 'after the knee', '123457', '1599', 'SCI Les Halles',
  pg_temp.u(91)::text]) x where case when x ~ '^\d+$'
    -- An amount is looked for beside the ids: a random one can hold its digits.
    then regexp_replace(current_setting('t.text'), '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}', '', 'g') else current_setting('t.text') end
    like '%' || x || '%'), 0, 'G: no name of a person, no note, no amount and no lessor');

-- ── H: a site, and a room in it ────────────────────────────────────────
insert into public.sites (id, workspace_id, name, sort_order) values
  (pg_temp.at('Barn'), pg_temp.a(), 'Barn', 6), (pg_temp.at('Depot'), pg_temp.a(), 'Depot', 7);
insert into public.levels (id, workspace_id, name, sort_order, site_id) values
  (pg_temp.at('Hayloft'), pg_temp.a(), 'Hayloft', 80, pg_temp.at('Barn')),
  (pg_temp.at('Mezzanine'), pg_temp.a(), 'Mezzanine', 81, null),
  (pg_temp.at('Terrace'), pg_temp.a(), 'Terrace', 82, null),
  (pg_temp.at('Balcony'), pg_temp.a(), 'Balcony', 83, null),
  (pg_temp.at('Garret'), pg_temp.a(), 'Garret', 84, null);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.at('Nook'), pg_temp.a(), pg_temp.at('Hayloft'), 'Nook', 0, 0, 40, 40),
  (pg_temp.at('Gallery'), pg_temp.a(), pg_temp.at('Terrace'), 'Gallery', 0, 0, 40, 40);
select set_config('t.barn', pg_temp.draft('Barn lease', 60, pg_temp.p('site', 'Barn'))::text, true);
select set_config('t.nook', pg_temp.draft('Nook lease', 61, pg_temp.p('office', 'Nook'))::text, true);
select is(pg_temp.activate(current_setting('t.barn')::jsonb, 62) ->> 'status', 'active', 'H: of two drafts, on a site and on a room in it, the first runs');
select is(pg_temp.activate(current_setting('t.nook')::jsonb, 63) ->> 'error', 'Nook is part of Barn, which the lease "Barn lease" covers already',
  'H: the second is refused when it is to run');
select is((select status || ' ' || revision from public.premises_leases where id = (current_setting('t.nook')::jsonb ->> 'id')::uuid), 'draft 1', 'H: readback: it is still a draft');
select is((select count(*)::int from public.lease_terms where lease_id = (current_setting('t.nook')::jsonb ->> 'id')::uuid), 0, 'H: without a term');
select is((select count(*)::int from public.expense_schedules where contract_id = (current_setting('t.nook')::jsonb ->> 'id')::uuid), 0, 'H: without a schedule');
select is((select count(*)::int from public.expense_occurrences o join public.expense_schedules s on s.id = o.schedule_id
  where s.workspace_id = pg_temp.a() and s.description = 'Nook lease'), 0, 'H: and without a charge');

-- ── I: a floor comes to another site ───────────────────────────────────
create function pg_temp.move(n int, p_floor text, p_site text) returns jsonb language sql as $$
  select pg_temp.run_as(n, format('select to_jsonb(public.set_level_site(%L, %L)::text)', pg_temp.at(p_floor), pg_temp.at(p_site)));
$$;
create function pg_temp.site_of(p_floor text) returns text language sql stable as $$
  select coalesce(s.name, '-') from public.levels v left join public.sites s on s.id = v.site_id where v.id = pg_temp.at(p_floor);
$$;
insert into public.members (id, workspace_id, user_id, managed_name, is_owner, is_admin, status, subscription_pct, joined_at) values
  (pg_temp.u(206), pg_temp.a(), pg_temp.u(6), 'Lea Blanc', false, false, 'active', 100, '2026-01-01');
insert into public.workspace_roles (id, workspace_id, key, permissions, names) values
  (pg_temp.u(301), pg_temp.a(), 'facilities', array['manageSites'], '{"en": "Facilities"}');
insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.a(), pg_temp.u(301), pg_temp.u(206));
select set_config('t.mezz', pg_temp.activate(pg_temp.draft('Upper lease', 70, pg_temp.p('level', 'Mezzanine'), pg_temp.p('office', 'Gallery')), 71)::text, true);
select set_config('t.garret', pg_temp.draft('Garret lease', 72, pg_temp.p('level', 'Garret'))::text, true);
select set_config('t.r', pg_temp.move(1, 'Mezzanine', 'Barn')::text, true);
select is(current_setting('t.r')::jsonb ->> 'error', 'Mezzanine is part of Barn, which the lease "Barn lease" covers already',
  'I: a floor one lease covers does not come to a site another one covers');
select is(concat_ws(' ', current_setting('t.r')::jsonb ->> 'code', current_setting('t.r')::jsonb #>> '{detail,reason}', current_setting('t.r')::jsonb #>> '{detail,lease,id}'),
  'DKG11 covered ' || (current_setting('t.barn')::jsonb ->> 'id'), 'I: refused as the lease itself would be');
select is(pg_temp.site_of('Mezzanine'), '-', 'I: readback: it stays where it was');
select is(pg_temp.move(1, 'Terrace', 'Barn') ->> 'error', 'Gallery is part of Barn, which the lease "Barn lease" covers already', 'I: nor does a floor of which only a room is covered');
select is(pg_temp.site_of('Terrace'), '-', 'I: readback: it stays too');
select is(pg_temp.run_as(1, format('with moved as (update public.levels set site_id = %L where id = %L returning 1) select to_jsonb(count(*)) from moved',
  pg_temp.at('Barn'), pg_temp.at('Mezzanine'))) ->> 'code', 'DKG11', 'I: the table itself refuses it as well');
select throws_ok(format('select public.merge_floor_plan(%L, %L)', pg_temp.a(), '[{"name": "Mezzanine", "site": "Barn"}]'), 'DKG11',
  'Mezzanine is part of Barn, which the lease "Barn lease" covers already', 'I: and so does a plan that is merged in');
select set_config('t.r', pg_temp.move(6, 'Mezzanine', 'Barn')::text, true);
select is(current_setting('t.r')::jsonb, jsonb_build_object('code', 'DKG11', 'error', 'this floor cannot belong to that site while a lease runs; ask somebody who reads the leases',
  'detail', jsonb_build_object('field', 'site_id', 'reason', 'covered')), 'I: who may move floors but not read leases is refused without the lease and its lessor');
select is(pg_temp.site_of('Mezzanine'), '-', 'I: readback: and moved nothing');
select is(pg_temp.move(6, 'Balcony', 'Barn') ->> 'code', null, 'I: they move a floor no lease covers');
select is(pg_temp.site_of('Balcony'), 'Barn', 'I: readback: it is there');
select is(pg_temp.move(1, 'Mezzanine', 'Depot') ->> 'code', null, 'I: a covered floor comes to a site no lease covers');
select is(pg_temp.site_of('Mezzanine'), 'Depot', 'I: readback: it is there');
select is(pg_temp.move(1, 'Garret', 'Barn') ->> 'code', null, 'I: a draft does not stop a move');
select is(pg_temp.site_of('Garret'), 'Barn', 'I: readback: it is there');
select is(pg_temp.activate(current_setting('t.garret')::jsonb, 73) ->> 'error', 'Garret is part of Barn, which the lease "Barn lease" covers already',
  'I: it is refused when it is to run');
select is(pg_temp.move(2, 'Balcony', 'Depot') ->> 'code', 'DKN01', 'I: a member without the right moves nothing');

-- ── J: the default site, in business B ─────────────────────────────────
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at) values
  (current_setting('t.b')::uuid, pg_temp.u(1), true, true, 'active', 100, '2026-01-01');
do $do$ begin perform set_config('t.a', current_setting('t.b'), true); end $do$;
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(92), pg_temp.a(), '1', 'Fonciere B', 'active');
update public.sites set name = 'Head office' where workspace_id = pg_temp.a() and is_default;
insert into public.sites (id, workspace_id, name, sort_order) values (pg_temp.at('Wing'), pg_temp.a(), 'Wing', 5);
insert into public.levels (id, workspace_id, name, sort_order, site_id) values
  (pg_temp.at('Wing floor'), pg_temp.a(), 'Wing floor', 50, pg_temp.at('Wing')), (pg_temp.at('Loose floor'), pg_temp.a(), 'Loose floor', 51, null);
create function pg_temp.lease_b(p_premises text, p_places jsonb, p_req int) returns jsonb language sql as $$
  select pg_temp.activate(pg_temp.save(null, 0, jsonb_build_object('supplier_id', pg_temp.u(92), 'premises', p_premises, 'starts_on', '2031-01-01',
    'places', p_places), p_req), p_req + 1);
$$;
select is(pg_temp.lease_b('Loose', jsonb_build_array(pg_temp.p('level', 'Loose floor', null, '2031-12-31')), 80) ->> 'status', 'active', 'J: a floor without a site is covered');
select set_config('t.wing', pg_temp.lease_b('Wing lease', jsonb_build_array(pg_temp.p('site', 'Wing', null, '2031-12-31')), 82)::text, true);
update public.sites set is_default = false where workspace_id = pg_temp.a() and is_default;
select throws_ok(format('update public.sites set is_default = true where id = %L', pg_temp.at('Wing')), 'DKG11', null,
  'J: a covered site does not become the default one while a covered floor says no site');
select is((select count(*)::int from public.sites where workspace_id = pg_temp.a() and is_default), 0, 'J: readback: it did not');
update public.sites set is_default = true where workspace_id = pg_temp.a() and name = 'Head office';
select is(pg_temp.lease_b('Head', jsonb_build_array(jsonb_build_object('kind', 'site', 'from', '2032-01-01',
  'id', (select id from public.sites where workspace_id = pg_temp.a() and is_default))), 84) ->> 'status', 'active', 'J: the default site is covered from 2032');
select is(pg_temp.lease_b('Wing floor lease', jsonb_build_array(pg_temp.p('level', 'Wing floor', '2032-01-01')), 86) ->> 'status', 'active', 'J: so is the floor of the wing');
select is(pg_temp.run_as(1, format('select to_jsonb(public.delete_site(%L)::text)', pg_temp.at('Wing'))) ->> 'error',
  'Wing floor is part of Head office, which the lease "Head" covers already', 'J: a site is not deleted when its floor would come to a covered one');
select is(pg_temp.site_of('Wing floor'), 'Wing', 'J: readback: the site and its floor are there');

select * from finish();
rollback;
