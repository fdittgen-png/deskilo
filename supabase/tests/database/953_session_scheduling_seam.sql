-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1263: one answer each for when a practitioner is open, when they are away, whether they are taken, whether a room is
-- taken and who gives a session. The open hours are the weekly ones less a dated span marked as not available, none on a
-- closure day, and an hour shorter or longer on the days the clocks change. A session takes its practitioner and its room
-- with its buffers, never against itself, and two that touch do not meet; a booking of the place above a room takes the
-- room, but nothing from a service given online. The hours are computed in one function only, and no client calls any of
-- the five. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005416' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the sessions and bookings: three days from now, on the business's calendar, inside the booking window
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
-- a wall time of that day, as an instant
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select (pg_temp.d() + p_hh::time) at time zone 'Europe/Paris'
$$;
create function pg_temp.span(p_from text, p_to text) returns tstzrange language sql stable as $$
  select tstzrange(pg_temp.at(p_from), pg_temp.at(p_to), '[)')
$$;
-- when Ana (501) is open on a day
create function pg_temp.open(p_day date) returns tstzmultirange language sql stable as $$
  select public.session_practitioner_open(pg_temp.u(101), pg_temp.u(501), p_day)
$$;
-- whether practitioner [p] is taken over a span of the day, session [p_except] left out
create function pg_temp.taken(p int, p_from text, p_to text, p_except int default null) returns boolean language sql stable as $$
  select public.session_practitioner_taken(pg_temp.u(101), pg_temp.u(p), pg_temp.span(p_from, p_to), pg_temp.u(p_except))
$$;
-- whether room [r] is taken over a span of the day, session [p_except] left out
create function pg_temp.room(r int, p_from text, p_to text, p_except int default null) returns boolean language sql stable as $$
  select public.session_room_taken(pg_temp.u(101), pg_temp.u(r), pg_temp.span(p_from, p_to), pg_temp.u(p_except))
$$;
-- the free times of service [s] with Eva (502) that day, as wall times
create function pg_temp.times(s int) returns text language sql stable as $$
  select coalesce(string_agg(to_char(t.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by t.starts_at), '')
    from public.session_free_times_core(pg_temp.u(101), pg_temp.u(s), pg_temp.u(502), pg_temp.d()) t
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'seam-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Seam', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.levels (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(601), 'O', 0, 0, 10, 10);
-- a massage in a treatment room and a talk given online, an hour each, offered every hour
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'treatment', 'on_site', 60),
  (pg_temp.u(302), pg_temp.u(101), 'Talk', 0, 60, 'appointment', 1, null, 'online', 60);
-- Cabin A is the office O; the annex is no place members book, and of another kind
insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin A', 'treatment', 1, 'office', pg_temp.u(602)),
  (pg_temp.u(402), pg_temp.u(101), 'Annex', 'annex', 1, null, null);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Eva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 302]) s;
delete from public.session_practitioner_engagements where practitioner_id in (pg_temp.u(501), pg_temp.u(502));
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) values
  (pg_temp.u(551), pg_temp.u(101), pg_temp.u(501), 'owner', '2026-01-01');
-- Ana works Tuesdays 9:00 to 12:00 and Sundays 1:00 to 4:00; on Tuesday 4 June 2030 not from 10:00 to 11:00. Eva works the
-- day of the bookings from 9:00 to 12:00
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available) values
  (pg_temp.u(101), pg_temp.u(501), 2, null, '09:00', '12:00', true),
  (pg_temp.u(101), pg_temp.u(501), 7, null, '01:00', '04:00', true),
  (pg_temp.u(101), pg_temp.u(501), null, '2030-06-04', '10:00', '11:00', false),
  (pg_temp.u(101), pg_temp.u(502), null, pg_temp.d(), '09:00', '12:00', true);
insert into public.closure_days (workspace_id, day, reason) values (pg_temp.u(101), '2030-06-18', 'Closed');

-- ── when a practitioner is open ──
select is(pg_temp.open('2030-06-11'), '{[2030-06-11 07:00+00, 2030-06-11 10:00+00)}'::tstzmultirange,
          'a Tuesday has the weekly hours, on the business''s clock');
select is(pg_temp.open('2030-06-04'),
          '{[2030-06-04 07:00+00, 2030-06-04 08:00+00), [2030-06-04 09:00+00, 2030-06-04 10:00+00)}'::tstzmultirange,
          'a dated span marked as not available is taken out of them');
select is(pg_temp.open('2030-06-05'), '{}'::tstzmultirange, 'a day without hours is empty');
select is(pg_temp.open('2030-06-18'), '{}'::tstzmultirange, 'a closure day is empty, whatever the weekly hours');
select is(pg_temp.open('2030-03-31'), '{[2030-03-31 00:00+00, 2030-03-31 02:00+00)}'::tstzmultirange,
          'the day the clocks go forward, 1:00 to 4:00 lasts two hours');
select is(pg_temp.open('2030-10-27'), '{[2030-10-26 23:00+00, 2030-10-27 03:00+00)}'::tstzmultirange,
          'the day they go back, it lasts four');
select is(public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), '2030-06-04 07:00+00', '2030-06-04 08:00+00'), true,
          'a time that fills an open span is worked');
select is(public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), '2030-06-04 07:30+00', '2030-06-04 08:30+00'), false,
          'one that reaches into the span taken out is not');
select is(public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), '2030-06-18 07:00+00', '2030-06-18 08:00+00'), false,
          'nor one on a closure day');

-- ── whether a practitioner is taken ──
-- Ana gives a massage in Cabin A from 10:00 to 11:00, with 15 minutes after it, and one in the annex was cancelled at 14:00
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, buffer_after_minutes,
                             capacity, origin, state) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), pg_temp.at('10:00'), pg_temp.at('11:00'), 15,
   1, 'single', 'scheduled'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(402), pg_temp.at('14:00'), pg_temp.at('15:00'), 0,
   1, 'single', 'cancelled');
select is(pg_temp.taken(501, '10:30', '11:30'), true, 'another session takes its practitioner');
select is(pg_temp.taken(501, '10:30', '11:30', 701), false, 'the excepted session does not');
select is(pg_temp.taken(502, '10:30', '11:30'), false, 'nor does it take another practitioner');
select is(pg_temp.taken(501, '09:00', '10:00'), false, 'a time that ends as the session starts is free');
select is(pg_temp.taken(501, '11:00', '12:00'), true, 'the buffer after it still counts');
select is(pg_temp.taken(501, '11:15', '12:15'), false, 'and is over at its end');
select is(pg_temp.taken(501, '14:00', '15:00'), false, 'a cancelled session takes nobody');

-- ── whether a room is taken ──
select is(pg_temp.room(401, '11:00', '12:00'), true, 'a session takes its room, its buffer included');
select is(pg_temp.room(401, '11:00', '12:00', 701), false, 'the excepted session does not');
select is(pg_temp.room(402, '10:00', '11:00'), false, 'nor does it take another room');
select is(pg_temp.times(301), '09:00', 'the massage is offered only while its one room is free');
-- the whole level above Cabin A is booked from 9:00 to 10:00
insert into public.reservations (id, workspace_id, member_id, level_id, starts_at, ends_at) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(202), pg_temp.u(601), pg_temp.at('09:00'), pg_temp.at('10:00'));
select is(pg_temp.room(401, '09:00', '10:00'), true, 'a booking of the place above it takes the room');
select is(pg_temp.room(401, '08:00', '09:00'), false, 'a time that ends as the booking starts is free');
select is(pg_temp.room(402, '09:00', '10:00'), false, 'a room that is no place members book is not taken by it');
select is(pg_temp.times(301), '', 'no room is left for the massage at any hour');
select is(pg_temp.times(302), '09:00,10:00,11:00', 'the talk given online needs none');
update public.reservations set status = 'cancelled' where id = pg_temp.u(801);
select is(pg_temp.room(401, '09:00', '10:00'), false, 'the booking cancelled, the room is free again');

-- ── who gives a session ──
select is((select string_agg(concat_ws(' ', g.practitioner_id, g.engagement_id, g.role, g."position"), ', ')
             from public.session_given_by(pg_temp.u(701)) g),
          concat_ws(' ', pg_temp.u(501), pg_temp.u(551), 'teacher', 0),
          'one row: the session''s practitioner, the teacher, under her engagement');
select is((select count(*)::int from public.session_given_by(pg_temp.u(799))), 0, 'no row for a session that does not exist');

-- ── one place for the hours, and no client's to call ──
select is((select string_agg(p.proname, ', ' order by p.proname) from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.prosrc ~ '\msession_practitioner_hours\M'),
          'session_practitioner_save_v1, session_practitioner_ways, setup_goal_appointment_missing, workspace_setup_status',
          'the hours are saved by the practitioner''s save, counted by the setup status and by the check of its first goal, and computed in one function');
select is((select count(*)::int from pg_proc p
            cross join unnest(array['anon', 'authenticated']) r
            where p.pronamespace = 'public'::regnamespace
              and p.proname in ('session_practitioner_open', 'session_practitioner_away', 'session_practitioner_taken',
                                'session_room_taken', 'session_given_by')
              and has_function_privilege(r, p.oid, 'execute')), 0, 'no client role calls any of the five');

-- ── when a practitioner is away ──
select is(public.session_practitioner_away(pg_temp.u(101), pg_temp.u(501), pg_temp.span('00:00', '23:00')),
          '{}'::tstzmultirange, 'nobody is away yet');
-- the function every absence will be added to, answering 9:30 to 10:00 on that Tuesday until the end of this test
create or replace function public.session_practitioner_away(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
returns tstzmultirange language sql stable security definer set search_path = public as
  $f$ select '{[2030-06-11 07:30+00, 2030-06-11 08:00+00)}'::tstzmultirange $f$;
select is(pg_temp.open('2030-06-11'),
          '{[2030-06-11 07:00+00, 2030-06-11 07:30+00), [2030-06-11 08:00+00, 2030-06-11 10:00+00)}'::tstzmultirange,
          'time away is taken out of the open hours');
select is(public.session_practitioner_works(pg_temp.u(101), pg_temp.u(501), '2030-06-11 07:00+00', '2030-06-11 08:00+00'), false,
          'and is not worked');

select * from finish();
rollback;
