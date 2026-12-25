-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An engagement of a practitioner can name rooms and a week of its own: the hours replace the practitioner's own week for
-- the services it covers, and a session under it stands in one of its rooms. With two engagements on one day a time is
-- offered only where one of them allows both the hour and a free room. Dated exceptions, closures, time away and the day
-- the clocks change count as before, and an engagement that names nothing leaves everything as it was. Rolled back.
begin;
select plan(46);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00047331' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the sessions: five days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 5
$$;
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select (pg_temp.d() + p_hh::time) at time zone 'Europe/Paris'
$$;
-- as person n, with more claims where given: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end, '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- as the server itself: ok, or the refusal's state and reason
create function pg_temp.server(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'ok';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end, '');
end $f$;
-- the free times of a service on the day with practitioner 501
create function pg_temp.times(p_service int default 302) returns text language sql as $f$
  select coalesce(string_agg(to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.starts_at), '')
    from public.session_free_times_core(pg_temp.u(101), pg_temp.u(p_service), pg_temp.u(501), pg_temp.d()) f
$f$;
create function pg_temp.session(p_id int, p_practitioner int, p_room int, p_hh text) returns text language sql as $f$
  select pg_temp.server(format(
    'insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
     values (%L, %L, %L, %L, %L, %L, %L, 1, ''single'', ''scheduled'')',
    pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(302), pg_temp.u(p_practitioner), pg_temp.u(p_room), pg_temp.at(p_hh), pg_temp.at(p_hh) + interval '1 hour'))
$f$;
-- as person n: saves Ana with her week and the engagements given; ok, or the refusal
create function pg_temp.save(n int, p_engagements jsonb) returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from pg_temp.run_as(n, format(
    'select public.session_practitioner_save_v1(%L, %L, ''Ana'', '''', %L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(501),
    array[pg_temp.u(302), pg_temp.u(303)], jsonb_build_array(jsonb_build_object('weekday', extract(isodow from pg_temp.d())::int, 'starts', '09:00', 'ends', '13:00')),
    p_engagements)) v
$f$;
-- one stretch of the day's weekday
create function pg_temp.hours(p_from text, p_to text) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_build_object('weekday', extract(isodow from pg_temp.d())::int, 'starts', p_from, 'ends', p_to))
$f$;
-- what the reader answers of an engagement, as the owner
create function pg_temp.read(p_engagement uuid) returns jsonb language sql as $f$
  select e from jsonb_array_elements(pg_temp.run_as(1, format('select public.session_practitioner_engagements_v1(%L)::text', pg_temp.u(101)))::jsonb) e
   where (e ->> 'id')::uuid = p_engagement
$f$;
-- as the owner: engagement p_engagement for session n, or for p_teacher in it; ok, or the refusal
create function pg_temp.choose(n int, p_engagement uuid, p_teacher int default null) returns text language sql as $f$
  select case when v like 'ERR%' then v else 'ok' end from pg_temp.run_as(1, format(
    'select public.session_engagement_set_v1(%L, %L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(n), p_engagement, pg_temp.u(p_teacher))) v
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Ana, who is a member; 3 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'engaged4733-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Engagements', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true, "memberAbsences": true}', '{"member": ["makeReservations"]}'),
  (pg_temp.u(102), 'Next door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"services": true, "sessions": true}', '{}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_step_minutes) values
  (pg_temp.u(302), pg_temp.u(101), 'Lesson', 0, 60, 'appointment', 1, 'on_site', 60), (pg_temp.u(303), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'on_site', 60);
insert into public.session_rooms (id, workspace_id, name, capacity, retired_at) values
  (pg_temp.u(401), pg_temp.u(101), 'Blue room', 6, null), (pg_temp.u(402), pg_temp.u(101), 'Green room', 6, null),
  (pg_temp.u(403), pg_temp.u(101), 'Red room', 6, null), (pg_temp.u(404), pg_temp.u(101), 'Cellar', 6, now()), (pg_temp.u(405), pg_temp.u(102), 'Elsewhere', 6, null);
do $$ begin perform set_config('deskilo.role_link', 'on', true); end $$;
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Ben', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[302, 303]) s;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, '09:00', '13:00' from unnest(array[501, 502]) p;

-- ── none: as before ──
select is(pg_temp.times(), '09:00,10:00,11:00,12:00', 'without an engagement the practitioner''s own week is offered');
select is(public.session_practitioner_open(pg_temp.u(101), pg_temp.u(501), pg_temp.d(), true, pg_temp.u(302)),
          public.session_practitioner_open(pg_temp.u(101), pg_temp.u(501), pg_temp.d()), 'with the service named or not');

-- ── one engagement, saved with its rooms and its hours ──
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('kind', 'employee', 'member_id', pg_temp.u(202), 'valid_from', '2026-01-01', 'service_ids', jsonb_build_array(pg_temp.u(302)),
            'room_ids', jsonb_build_array(pg_temp.u(401)), 'hours', pg_temp.hours('09:00', '11:00')))), 'ok', 'an engagement is added with a room and hours');
create temp table a as select id from public.session_practitioner_engagements where practitioner_id = pg_temp.u(501);
select is((select jsonb_build_object('room_ids', r -> 'room_ids', 'hours', r -> 'hours') from (select pg_temp.read((select id from a)) r) x),
          jsonb_build_object('room_ids', jsonb_build_array(pg_temp.u(401)), 'hours', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from pg_temp.d())::int, 'starts', '09:00:00', 'ends', '11:00:00'))),
          'and read back with both');
select is(pg_temp.times(), '09:00,10:00', 'its hours replace the practitioner''s week for the service it covers');
select is(pg_temp.times(303), '09:00,10:00,11:00,12:00', 'and for no other service');
select is(public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), pg_temp.at('12:00'), pg_temp.at('13:00'), pg_temp.u(302))::text || ' '
          || public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), pg_temp.at('12:00'), pg_temp.at('13:00'))::text, 'false true',
          'at 12:00 she does not work for the service, and works as far as nobody names one');
select is(pg_temp.session(701, 501, 402, '15:00'), 'DKO02 room_engagement', 'a session in another room than the engagement''s is refused');
select is(pg_temp.session(701, 501, null, '20:00') , 'DKO01 room_required', 'a lesson on site still needs a room');
select is(pg_temp.session(701, 501, 401, '15:00'), 'ok', 'in its room it stands');
select is(pg_temp.server(format('update public.sessions set room_id = %L where id = %L', pg_temp.u(402), pg_temp.u(701))), 'DKO02 room_engagement', 'and is not moved into another');

-- ── two engagements on one day, each with its room and its hours ──
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) values (pg_temp.u(602), pg_temp.u(101), pg_temp.u(501), 'contractor', '2026-01-01');
insert into public.session_practitioner_engagement_rooms (workspace_id, engagement_id, room_id) values (pg_temp.u(101), pg_temp.u(602), pg_temp.u(402));
insert into public.session_practitioner_engagement_hours (workspace_id, engagement_id, weekday, starts, ends) values (pg_temp.u(101), pg_temp.u(602), extract(isodow from pg_temp.d())::int, '11:00', '13:00');
select is(pg_temp.times(), '09:00,10:00,11:00,12:00', 'the hours of both are offered');
select is(pg_temp.session(702, 502, 401, '09:00') || ' ' || pg_temp.session(703, 502, 401, '12:00'), 'ok ok', 'somebody else is in the blue room at 9:00 and at 12:00');
select is(pg_temp.times(), '10:00,11:00,12:00', '9:00 is not offered in the room of the other engagement; 12:00 has its own');
create temp table booked as select pg_temp.run_as(1, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(920),
  pg_temp.u(302), pg_temp.u(501), pg_temp.at('11:00'), pg_temp.u(201))) as answer;
select is((select room_id from public.sessions where id = (select (answer::jsonb ->> 'session_id')::uuid from booked)), pg_temp.u(402), 'an appointment at 11:00 is placed in the green room though the blue one is free');
select is(pg_temp.session(704, 501, 403, '16:00'), 'DKO02 room_engagement', 'a room of neither is refused');
select is(pg_temp.session(704, 501, 402, '16:00'), 'ok', 'while none is chosen, one that allows the room is enough');
create temp table moved as select pg_temp.run_as(1, format('select public.appointment_reassign_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(921),
  (select answer::jsonb ->> 'session_id' from booked), pg_temp.u(502), pg_temp.u(403))) as answer;
select is((select answer::jsonb ->> 'room_id' from moved), pg_temp.u(403)::text, 'the appointment goes to Ben, into the red room');
select is(pg_temp.run_as(1, format('select public.appointment_reassign_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(922), (select answer::jsonb ->> 'session_id' from booked), pg_temp.u(501))),
          'ERR DKO08 no_room', 'and not back to Ana there: no engagement of hers is for that room');
select is(pg_temp.run_as(1, format('select public.appointment_reassign_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(923), (select answer::jsonb ->> 'session_id' from booked), pg_temp.u(501), pg_temp.u(401))),
          'ERR DKO08 no_room', 'nor into the room of the engagement that has other hours');
delete from public.session_practitioner_engagement_hours where engagement_id = pg_temp.u(602);
select is(public.session_practitioner_open(pg_temp.u(101), pg_temp.u(501), pg_temp.d(), true, pg_temp.u(302)), tstzmultirange(tstzrange(pg_temp.at('09:00'), pg_temp.at('13:00'))),
          'an engagement without hours brings the practitioner''s own week');
select is(pg_temp.times(), '09:00,10:00,11:00,12:00', 'in its own room, so 9:00 is offered again');

-- ── choosing one for a session that stands ──
select is(pg_temp.choose(701, pg_temp.u(602)), 'ERR DKO02 room_engagement', 'an engagement for another room is not chosen for a session in the blue room');
select is(pg_temp.choose(701, (select id from a)), 'ok', 'the one for the blue room is');
insert into public.service_categories (id, workspace_id, code, label) values (pg_temp.u(801), pg_temp.u(101), 'c_lessons', 'Lessons');
insert into public.service_category_rooms (workspace_id, category_id, room_id) values (pg_temp.u(101), pg_temp.u(801), pg_temp.u(403));
update public.services set category_id = pg_temp.u(801) where id = pg_temp.u(302);
select is(pg_temp.choose(704, pg_temp.u(602)), 'ok', 'the rooms of the activity, named after the session was placed, are not asked');
update public.services set category_id = null where id = pg_temp.u(302);
-- a class, which can have a second teacher
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values (pg_temp.u(304), pg_temp.u(101), 'Yoga', 0, 60, 'class', 8, 'on_site');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) select pg_temp.u(101), pg_temp.u(p), pg_temp.u(304) from unnest(array[501, 502]) p;
select is(pg_temp.server(format('insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
     values (%L, %L, %L, %L, %L, %L, %L, 8, ''single'', ''scheduled'')', pg_temp.u(705), pg_temp.u(101), pg_temp.u(304), pg_temp.u(502), pg_temp.u(401), pg_temp.at('20:00'), pg_temp.at('21:00')))
  || ' ' || pg_temp.server(format('insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position) values (%L, %L, %L, ''teacher'', 1)', pg_temp.u(101), pg_temp.u(705), pg_temp.u(501))),
  'ok ok', 'Ana teaches a class with Ben in the blue room');
select is((select engagement_id from public.session_leaders where session_id = pg_temp.u(705) and practitioner_id = pg_temp.u(501)), pg_temp.u(602), 'her one engagement for it is taken without a question');
select is(pg_temp.choose(705, pg_temp.u(602), 501), 'ERR DKO02 room_engagement', 'chosen by a person, it is held to its rooms for a second teacher as well');
insert into public.session_practitioner_engagement_rooms (workspace_id, engagement_id, room_id) values (pg_temp.u(101), pg_temp.u(602), pg_temp.u(401));
select is(pg_temp.choose(705, pg_temp.u(602), 501), 'ok', 'and is chosen once the blue room is one of them');
delete from public.session_practitioner_engagement_rooms where engagement_id = pg_temp.u(602);
select is(pg_temp.choose(701, pg_temp.u(602)), 'ok', 'an engagement that names no room is chosen for any');
insert into public.session_practitioner_engagement_rooms (workspace_id, engagement_id, room_id) values (pg_temp.u(101), pg_temp.u(602), pg_temp.u(402));

-- ── dated exceptions, time away, a closure ──
insert into public.session_practitioner_hours (workspace_id, practitioner_id, on_date, starts, ends, available) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.d(), '12:00', '13:00', false), (pg_temp.u(101), pg_temp.u(501), pg_temp.d(), '18:00', '19:00', true);
select is(pg_temp.times(), '09:00,10:00,11:00,18:00', 'a dated exception counts under every engagement');
insert into public.member_absences (workspace_id, member_id, kind, starts_at, ends_at, first_day, last_day, state)
values (pg_temp.u(101), pg_temp.u(202), 'leave', pg_temp.at('00:00'), pg_temp.at('11:00'), pg_temp.d(), pg_temp.d(), 'approved');
select is(pg_temp.times(), '11:00,18:00', 'so does time away');
select is(public.session_practitioner_open(pg_temp.u(101), pg_temp.u(501), pg_temp.d(), false, pg_temp.u(302)) @> tstzrange(pg_temp.at('09:00'), pg_temp.at('10:00')), true, 'unless it is asked without');
insert into public.closure_days (workspace_id, day) values (pg_temp.u(101), pg_temp.d());
select is(pg_temp.times(), '', 'and a closed day has no hours at all');
-- 28 March 2027: at 2:00 the clocks go to 3:00
insert into public.session_practitioner_engagement_hours (workspace_id, engagement_id, weekday, starts, ends) values (pg_temp.u(101), pg_temp.u(602), 7, '01:00', '04:00');
delete from public.session_practitioner_engagement_hours where engagement_id = (select id from a);
insert into public.session_practitioner_engagement_hours (workspace_id, engagement_id, weekday, starts, ends) select pg_temp.u(101), id, 7, '02:10', '02:50' from a;
select is(public.session_practitioner_open(pg_temp.u(101), pg_temp.u(501), '2027-03-28', true, pg_temp.u(302)),
          tstzmultirange(tstzrange('2027-03-28 00:00+00', '2027-03-28 02:00+00')), 'on the day the clocks change three hours on the wall are two, and hours inside the skipped one are none');

-- ── saving again: written whole when sent, left when not ──
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', (select id from a), 'hours', pg_temp.hours('10:00', '12:00')))), 'ok', 'the hours alone are changed');
select is((select (r -> 'room_ids')::text || ' ' || (r #>> '{hours,0,starts}') || ' ' || coalesce(r ->> 'valid_until', 'open') from (select pg_temp.read((select id from a)) r) x),
          jsonb_build_array(pg_temp.u(401))::text || ' 10:00:00 open', 'the room and the end stay');
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', (select id from a), 'room_ids', null, 'hours', '[]'::jsonb))), 'ok', 'null or an empty list');
select is((select (r -> 'room_ids')::text || (r -> 'hours')::text from (select pg_temp.read((select id from a)) r) x), '[][]', 'empties them');
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', (select id from a), 'room_ids', jsonb_build_array(pg_temp.u(405))))), 'ERR DKO01 engagement_rooms', 'a room of another business is refused');
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', (select id from a), 'room_ids', jsonb_build_array(pg_temp.u(404))))), 'ERR DKO01 engagement_rooms', 'so is one no longer in use');
select is(pg_temp.save(1, jsonb_build_array(jsonb_build_object('id', (select id from a), 'hours', pg_temp.hours('12:00', '10:00')))), 'ERR DKO01 engagement_hours', 'and hours that end before they start');

-- ── who reads and who writes ──
select is(pg_temp.run_as(1, 'select (select count(*) from public.session_practitioner_engagement_rooms) || '' '' || (select count(*) from public.session_practitioner_engagement_hours)'), '1 1', 'whoever manages the services reads the rooms and the hours');
select is(pg_temp.run_as(2, 'select (select count(*) from public.session_practitioner_engagement_rooms) || '' '' || (select count(*) from public.session_practitioner_engagement_hours)') || ' '
          || pg_temp.run_as(3, 'select (select count(*) from public.session_practitioner_engagement_rooms) || '' '' || (select count(*) from public.session_practitioner_engagement_hours)') || ' '
          || pg_temp.run_as(1, 'select (select count(*) from public.session_practitioner_engagement_rooms) || '' '' || (select count(*) from public.session_practitioner_engagement_hours)', '{"client_id": "assistant"}'),
          '0 0 0 0 0 0', 'no other member, no other business and no assistant does');
select is(pg_temp.save(2, '[]'), 'ERR DKN01', 'nor does a member save them');
select is(pg_temp.run_as(2, format('insert into public.session_practitioner_engagement_rooms (workspace_id, engagement_id, room_id) values (%L, %L, %L) returning ''x''', pg_temp.u(101), pg_temp.u(602), pg_temp.u(401))), 'ERR 42501', 'or writes one beside the command');

select * from finish();
rollback;
