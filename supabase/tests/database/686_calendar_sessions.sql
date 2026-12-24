-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3636 (1085): a person's classes are in their calendar. calendar_items() answers the kind 'session' while the sessions
-- are on: a member sees the classes they booked or wait for, never a cancelled booking; who manages the services also
-- sees every scheduled session once, never a draft; who manages the bookings sees a member's classes in that member's
-- calendar; whoever leads a class sees it without any right, once, with their role; a business with the sessions off
-- answers none; asking for other kinds answers none. Rolled back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003636' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the session rows the calendar of [p_member] (null: the caller's own) answers [n], as one sorted text
create function pg_temp.sessions_seen(n int, p_ws int, p_member int default null, p_kinds text[] default null)
returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  select coalesce(string_agg(i->>'title' || '/' || (i->>'body') || '/' || (i->>'status') || '/' || (i->'link'->>'type'),
                             ', ' order by i->>'at', i->>'title'), '')
    into v
    from jsonb_array_elements((public.calendar_items(pg_temp.u(p_ws), '2030-03-02 00:00Z', '2030-03-09 00:00Z', p_kinds,
                                                     case when p_member is not null then pg_temp.u(p_member) end))->'items') i
   where i->>'kind' = 'session';
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- the same rows of the caller's own calendar with their hour, their link, whether it opens the roster, and the role led in
create function pg_temp.led(n int, p_ws int) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  select coalesce(string_agg(concat_ws('/', i->>'title', to_char((i->>'at')::timestamptz at time zone 'UTC', 'DD'), i->>'status',
                                       i->'link'->>'type', i->'link'->>'roster', coalesce(i->>'role', '-')),
                             ', ' order by i->>'at', i->>'title'), '')
    into v
    from jsonb_array_elements((public.calendar_items(pg_temp.u(p_ws), '2030-03-02 00:00Z', '2030-03-09 00:00Z'))->'items') i
   where i->>'kind' = 'session';
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3636-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(102), 'Studio off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(303), pg_temp.u(102), 'Yoga off', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12),
  (pg_temp.u(402), pg_temp.u(102), 'Room off', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(102), 'Eva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302)),
  (pg_temp.u(102), pg_temp.u(502), pg_temp.u(303));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(ws), pg_temp.u(svc), pg_temp.u(pr), pg_temp.u(room), t::timestamptz,
       t::timestamptz + interval '1 hour', 8, 'single', st
  from (values (1, 101, 301, 501, 401, '2030-03-04 08:00Z', 'scheduled'),
               (2, 101, 302, 501, 401, '2030-03-05 08:00Z', 'scheduled'),
               (3, 101, 301, 501, 401, '2030-03-06 08:00Z', 'draft'),
               (4, 102, 303, 502, 402, '2030-03-04 08:00Z', 'scheduled')) v(n, ws, svc, pr, room, t, st);
-- member 2 booked the yoga and cancelled the pilates; the owner booked the pilates; member 2 booked too where it is off
insert into public.session_bookings (id, workspace_id, session_id, member_id) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(701), pg_temp.u(202)),
  (pg_temp.u(803), pg_temp.u(101), pg_temp.u(702), pg_temp.u(201)),
  (pg_temp.u(804), pg_temp.u(102), pg_temp.u(704), pg_temp.u(204));
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, cancelled_at) values
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(702), pg_temp.u(202), 'cancelled', now());
update public.workspaces set feature_flags = '{"services": true, "sessions": false}' where id = pg_temp.u(102);

-- ── a member ──
select is(pg_temp.sessions_seen(2, 101), 'Yoga/Studio 1/booked/session',
          'a member sees the class they booked, its room and state, and never the one they cancelled');
select is(pg_temp.sessions_seen(2, 101, null, array['session']), 'Yoga/Studio 1/booked/session', 'asked for alone, the same');
select is(pg_temp.sessions_seen(2, 101, null, array['reservation','event']), '', 'asked for other kinds, none');
select is(pg_temp.sessions_seen(3, 101), '', 'a member who booked nothing sees no class');
update public.session_bookings set state = 'waiting', waiting_position = 1 where id = pg_temp.u(801);
select is(pg_temp.sessions_seen(2, 101), 'Yoga/Studio 1/waiting/session', 'a class they wait for is in their calendar too');
update public.session_bookings set state = 'booked', waiting_position = null where id = pg_temp.u(801);
select is(pg_temp.sessions_seen(3, 101, 202), '', 'a plain member never reads another member''s classes');

-- ── who manages the services ──
select is(pg_temp.sessions_seen(1, 101), 'Yoga/Studio 1/scheduled/timetable, Pilates/Studio 1/booked/session',
          'the owner sees every scheduled session, their own booking as theirs, once, and never a draft');
select is((select count(*)::int from jsonb_array_elements(
             (select public.calendar_items(pg_temp.u(101), '2030-03-02 00:00Z', '2030-03-09 00:00Z', array['session'], null)
               from (select set_config('request.jwt.claims',
                       jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true)) c)->'items')),
          2, 'two rows: the scheduled yoga and the owner''s pilates');
select is(pg_temp.sessions_seen(1, 101, 202), 'Yoga/Studio 1/booked/session',
          'in a member''s calendar, the owner sees that member''s classes, and none of the business''s');

-- ── who leads a class ──
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(503), pg_temp.u(101), 'Cleo', pg_temp.u(203));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(503), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(503), pg_temp.u(302));
insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position) values
  (pg_temp.u(101), pg_temp.u(701), pg_temp.u(503), 'teacher', 1),
  (pg_temp.u(101), pg_temp.u(702), pg_temp.u(503), 'organiser', 1),
  (pg_temp.u(101), pg_temp.u(703), pg_temp.u(503), 'teacher', 1);
select is(pg_temp.led(3, 101), 'Yoga/04/scheduled/session/true/teacher, Pilates/05/scheduled/session/true/organiser',
          'a co-teacher without any right sees the classes they lead with their role and the way to the roster, never a draft');
select is(pg_temp.led(2, 101), 'Yoga/04/booked/session/-', 'a member who only booked leads nothing');
insert into public.session_bookings (id, workspace_id, session_id, member_id) values
  (pg_temp.u(805), pg_temp.u(101), pg_temp.u(701), pg_temp.u(203));
select is(pg_temp.led(3, 101), 'Yoga/04/booked/session/teacher, Pilates/05/scheduled/session/true/organiser',
          'a class one leads and booked too shows once, as the booking, with the role');
select is(pg_temp.sessions_seen(1, 101, 203), 'Yoga/Studio 1/booked/session',
          'in a member''s calendar, who manages the bookings sees what that member booked');
update public.session_practitioners set member_id = pg_temp.u(201) where id = pg_temp.u(501);
select is(pg_temp.led(1, 101), 'Yoga/04/scheduled/timetable/teacher, Pilates/05/booked/session/teacher',
          'the lead who manages the services too sees each class once');
update public.sessions set starts_at = '2030-03-07 08:00Z', ends_at = '2030-03-07 09:00Z' where id = pg_temp.u(702);
select is(pg_temp.led(3, 101), 'Yoga/04/booked/session/teacher, Pilates/07/scheduled/session/true/organiser',
          'a class moved to another day shows once, on its new day');
delete from public.session_leaders where practitioner_id = pg_temp.u(503) and session_id = pg_temp.u(702);
select is(pg_temp.led(3, 101), 'Yoga/04/booked/session/teacher', 'a class one no longer leads is gone');
update public.members set status = 'exited' where id = pg_temp.u(203);
select throws_ok($$select pg_temp.led(3, 101)$$, null, null, 'who is no longer an active member reads no calendar there');

-- ── the sessions off ──
update public.session_practitioners set member_id = pg_temp.u(204) where id = pg_temp.u(502);
select is(pg_temp.led(2, 102), '', 'nor the classes one leads there');
select is(pg_temp.sessions_seen(2, 102), '', 'a business with the sessions off answers no class, booked or not');
select is((select count(*)::int from public.session_bookings where id = pg_temp.u(804)), 1,
          'the booking there is still stored: only the calendar leaves it out');

select * from finish();
rollback;
