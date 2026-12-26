-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- How full the classes were and who came: one row per class held, five figures made of those rows, cut and filtered,
-- and the classes behind each figure. All counts below are worked out by hand.
--
-- The week from Monday 2 to Sunday 8 November 2026, Paris:
--
--   class  when       service  room  teacher  offered  came  not come  late, not refilled  taken  waiting
--   701    Mon 09:00  Yoga     A     Ana           12     9         1                   0     10        0
--   702    Tue 18:00  Pilates  B     Ben           10     8         0                   0      8        0
--   703    Wed 09:00  Yoga     A     Ana           12     8         0                   1      9        0
--   704    Thu 18:00  Pilates  B     Ben            8     7         1                   0      8        2
--   705    Fri 09:00  Yoga     A     Ana           10     4         0                   0      4        0
--                                                  52    36         2                   1     39        2
--
--   How full: 39 of 52 = 75.0 %. Who came: 36 of 38. In 704 one person cancelled late and another took the place: it
--   counts once. In 702 one person cancelled in time: nothing is left of it. A class called off, one never published,
--   an appointment and a class of another business lie in the same week and are not counted.
begin;
select plan(81);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000993' || lpad(n::text, 5, '0'))::uuid $$;
-- A time of the wall clock in Paris.
create function pg_temp.at(p_local timestamp) returns timestamptz language sql immutable as $$ select p_local at time zone 'Europe/Paris' $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'full' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"workspaceOverview": true, "workspaceStatus": true, "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "customRoles": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business; 2 reads the analytics and the lists; 3 reads the lists and the people, not the analytics;
-- 4 reads the analytics, the lists and the people; 5 owns the other business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '', 0, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(252), pg_temp.u(101), 'analyst', array['viewAnalytics', 'viewRoster']),
  (pg_temp.u(253), pg_temp.u(101), 'desk', array['viewRoster', 'viewPersonalData']),
  (pg_temp.u(254), pg_temp.u(101), 'lead', array['viewAnalytics', 'viewRoster', 'viewPersonalData']);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(250 + n), pg_temp.u(200 + n) from generate_series(2, 4) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 10, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Room A', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Room B', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben'), (pg_temp.u(503), pg_temp.u(101), 'Cleo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502, 503]) p, unnest(array[301, 302]) s;
-- fourteen customers without an account
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin)
select pg_temp.u(1000 + n), pg_temp.u(101), null, false, false, 'active', 'Secret Name ' || n, 0, 'blocked', 'invited' from generate_series(1, 14) n;

-- The classes are written as they stand once over: no trigger is asked here.
set local session_replication_role = replica;
create function pg_temp.co(p_ws int) returns uuid language sql stable as $$ select w.company_id from public.workspaces w where w.id = pg_temp.u(p_ws) $$;
-- A class of an hour, given by the teachers named; the first of them leads it.
create function pg_temp.class(p_id int, p_at timestamp, p_service int, p_room int, p_teachers int[], p_capacity int,
                              p_state text default 'completed', p_origin text default 'single', p_ws int default 101) returns void language sql as $$
  insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_service), pg_temp.u(p_teachers[1]),
          case when p_room is not null then pg_temp.u(p_room) end, pg_temp.at(p_at), pg_temp.at(p_at) + interval '1 hour',
          tstzrange(pg_temp.at(p_at), pg_temp.at(p_at) + interval '1 hour'), p_capacity, p_origin, p_state);
  insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position)
  select pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_id), pg_temp.u(t.id), 'teacher', t.n - 1 from unnest(p_teachers) with ordinality t(id, n) $$;
-- The customers p_first to p_last of a class, booked two days before it, all in one state.
create function pg_temp.people(p_class int, p_first int, p_last int, p_state text) returns void language sql as $$
  insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, waiting_position, cancel_deadline, created_datetime)
  select s.workspace_id, s.company_id, s.id, pg_temp.u(1000 + n), p_state, case when p_state = 'waiting' then n end,
         case when p_state <> 'waiting' then s.starts_at - interval '12 hours' end, s.starts_at - interval '2 days'
    from public.sessions s, generate_series(p_first, p_last) n where s.id = pg_temp.u(p_class) $$;
-- One customer who cancelled that long before the start; a negative time is after it.
create function pg_temp.left_class(p_class int, p_n int, p_before interval, p_late boolean, p_side text, p_had_place boolean default true) returns void language sql as $$
  insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, cancelled_at, cancelled_late, cancelled_side, cancel_deadline, created_datetime)
  select s.workspace_id, s.company_id, s.id, pg_temp.u(1000 + p_n), 'cancelled', s.starts_at - p_before, p_late, p_side,
         case when p_had_place then s.starts_at - interval '12 hours' end, s.starts_at - interval '2 days'
    from public.sessions s where s.id = pg_temp.u(p_class) $$;
-- When a customer's place in a class was asked for.
create function pg_temp.booked_before(p_class int, p_n int, p_before interval) returns void language sql as $$
  update public.session_bookings b set created_datetime = s.starts_at - p_before
    from public.sessions s where s.id = pg_temp.u(p_class) and b.session_id = s.id and b.member_id = pg_temp.u(1000 + p_n) and b.state <> 'cancelled' $$;

do $$ begin
  -- the week worked out above
  perform pg_temp.class(701, '2026-11-02 09:00', 301, 401, '{501}', 12);
  perform pg_temp.people(701, 1, 9, 'attended'); perform pg_temp.people(701, 10, 10, 'no_show');
  perform pg_temp.class(702, '2026-11-03 18:00', 302, 402, '{502}', 10);
  perform pg_temp.people(702, 1, 8, 'attended'); perform pg_temp.left_class(702, 9, '20 hours', false, 'person');
  perform pg_temp.class(703, '2026-11-04 09:00', 301, 401, '{501}', 12);
  perform pg_temp.people(703, 1, 8, 'attended'); perform pg_temp.left_class(703, 9, '3 hours', true, 'person');
  perform pg_temp.class(704, '2026-11-05 18:00', 302, 402, '{502}', 8);
  perform pg_temp.people(704, 1, 7, 'attended'); perform pg_temp.people(704, 8, 8, 'no_show');
  perform pg_temp.left_class(704, 9, '6 hours', true, 'person'); perform pg_temp.booked_before(704, 7, '5 hours');
  perform pg_temp.people(704, 10, 11, 'waiting');
  perform pg_temp.class(705, '2026-11-06 09:00', 301, 401, '{501}', 10, 'scheduled');
  perform pg_temp.people(705, 1, 4, 'attended');
  -- in the same week, and none of it counts
  perform pg_temp.class(706, '2026-11-07 09:00', 301, 401, '{501}', 12, 'cancelled'); perform pg_temp.left_class(706, 1, '1 day', false, null);
  perform pg_temp.class(707, '2026-11-07 11:00', 301, 401, '{501}', 12, 'draft');
  perform pg_temp.class(708, '2026-11-07 14:00', 301, 401, '{501}', 1, 'completed', 'appointment'); perform pg_temp.people(708, 1, 1, 'attended');
  perform pg_temp.class(709, '2026-11-04 09:00', 301, 401, '{501}', 9, 'completed', 'single', 102);
  -- the week of the change of the clocks (25 October) and its edges: the last half hour of it, the first of the next
  perform pg_temp.class(711, '2026-10-24 09:00', 301, 401, '{501}', 10); perform pg_temp.people(711, 1, 6, 'attended');
  perform pg_temp.class(712, '2026-10-25 09:00', 301, 401, '{501}', 10); perform pg_temp.people(712, 1, 5, 'attended');
  perform pg_temp.class(713, '2026-10-25 23:30', 301, 402, '{502}', 10); perform pg_temp.people(713, 1, 1, 'attended');
  perform pg_temp.class(714, '2026-10-26 00:00', 301, 401, '{501}', 10); perform pg_temp.people(714, 1, 2, 'attended');
  -- a week in which Cleo has two customers, Ben six and Ana eight
  perform pg_temp.class(721, '2026-11-09 09:00', 301, 401, '{501}', 10); perform pg_temp.people(721, 1, 8, 'attended');
  perform pg_temp.class(722, '2026-11-10 09:00', 302, 402, '{502}', 10); perform pg_temp.people(722, 1, 6, 'attended');
  perform pg_temp.class(723, '2026-11-11 09:00', 302, 402, '{503}', 10); perform pg_temp.people(723, 1, 2, 'attended');
  -- a week with a class given by Ana and Ben together; Cleo organises it and is no teacher of it
  perform pg_temp.class(731, '2026-11-16 09:00', 301, 401, '{501,502}', 10); perform pg_temp.people(731, 1, 6, 'attended');
  perform pg_temp.class(732, '2026-11-17 09:00', 301, null, '{501}', 10); perform pg_temp.people(732, 1, 5, 'attended');
  insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position)
  values (pg_temp.u(101), pg_temp.co(101), pg_temp.u(731), pg_temp.u(503), 'organiser', 2);
  -- a week whose only class was called off
  perform pg_temp.class(741, '2026-11-24 09:00', 301, 401, '{501}', 12, 'cancelled');
  -- one day each: more people than places; a class nobody marked; places given back after the start
  perform pg_temp.class(751, '2026-12-01 09:00', 301, 401, '{501}', 3); perform pg_temp.people(751, 1, 4, 'attended');
  perform pg_temp.left_class(751, 5, '3 hours', true, 'person');
  perform pg_temp.class(752, '2026-12-02 09:00', 301, 401, '{501}', 10, 'scheduled'); perform pg_temp.people(752, 1, 3, 'booked');
  perform pg_temp.class(753, '2026-12-03 09:00', 301, 401, '{501}', 10); perform pg_temp.people(753, 1, 3, 'attended');
  perform pg_temp.left_class(753, 4, '-10 minutes', false, 'business');
  perform pg_temp.left_class(753, 5, '-10 minutes', false, 'person', false);
  perform pg_temp.left_class(753, 6, '1 minute', false, 'person', false);
  -- two late cancellations in a class with room to spare, and one place given between them
  perform pg_temp.class(754, '2026-12-04 09:00', 301, 401, '{501}', 10); perform pg_temp.people(754, 1, 3, 'attended');
  perform pg_temp.left_class(754, 5, '3 hours', true, 'person'); perform pg_temp.booked_before(754, 3, '2 hours');
  perform pg_temp.left_class(754, 6, '1 hour', true, 'person');
end $$;
set local session_replication_role = origin;

-- A class of two places through the app's own functions: 1 and 2 are booked, 3 waits; 1 cancels late and 3 moves up;
-- then the business takes 2 out. Nobody took that second place, so one place of two was taken, and no late
-- cancellation is left. Only the answer kept with the cancellation says that 3 was given the place after it.
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
values (pg_temp.u(761), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), now() + interval '9 hours', now() + interval '10 hours', 2, 'single', 'scheduled');
do $$ declare n int; begin
  for n in 1 .. 3 loop perform public.session_book_core(pg_temp.u(101), pg_temp.u(761), pg_temp.u(1000 + n), true, false); end loop;
  perform public.session_cancel_core(pg_temp.u(101), pg_temp.u(1901), b.id) from public.session_bookings b where b.session_id = pg_temp.u(761) and b.member_id = pg_temp.u(1001);
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform public.session_cancel_core(pg_temp.u(101), pg_temp.u(1902), b.id) from public.session_bookings b where b.session_id = pg_temp.u(761) and b.member_id = pg_temp.u(1002);
end $$;
select is((select string_agg(b.state || coalesce(':' || b.cancelled_late || ':' || b.cancelled_side, ''), ', ' order by b.member_id) from public.session_bookings b where b.session_id = pg_temp.u(761)),
  'cancelled:true:person, cancelled:false:business, booked', 'the app''s own functions leave the class as described');
-- the class is moved to 7 December as if it had been so, each step at its own time
set local session_replication_role = replica;
update public.sessions set starts_at = pg_temp.at('2026-12-07 09:00'), ends_at = pg_temp.at('2026-12-07 10:00'), state = 'completed' where id = pg_temp.u(761);
update public.session_bookings b set created_datetime = pg_temp.at('2026-12-05 09:00'),
       cancelled_at = case b.member_id when pg_temp.u(1001) then pg_temp.at('2026-12-07 04:00') when pg_temp.u(1002) then pg_temp.at('2026-12-07 05:00') end,
       state = case when b.state = 'booked' then 'attended' else b.state end
 where b.session_id = pg_temp.u(761);
set local session_replication_role = origin;

create function pg_temp.as_user(n int, p_extra jsonb default '{}') returns void language sql as $$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_extra)::text, true) $$;
-- The figures of the days from p_from up to p_to as the person n, or the code they were refused with.
create function pg_temp.fig(n int, p_from date, p_to date, p_cut text default null, p_by text default null, p_value text default null, p_ws int default 101, p_extra jsonb default '{}')
returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(n, p_extra);
  return public.kpi_sessions(pg_temp.u(p_ws), pg_temp.at(p_from::timestamp), pg_temp.at(p_to::timestamp), p_cut, p_by, p_value);
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
-- The classes behind them, the same way.
create function pg_temp.rows(n int, p_from date, p_to date, p_by text default null, p_value text default null, p_ws int default 101, p_extra jsonb default '{}')
returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(n, p_extra);
  return public.kpi_session_rows_v1(pg_temp.u(p_ws), pg_temp.at(p_from::timestamp), pg_temp.at(p_to::timestamp), p_by, p_value);
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
-- "above/below" of one figure, "none" where there is nothing to divide by.
create function pg_temp.of(p jsonb, p_kpi text) returns text language sql immutable as $$
  select case when p #>> array['figures', 'sessions.' || p_kpi, 'denominator'] = '0' then 'none'
              else (p #>> array['figures', 'sessions.' || p_kpi, 'numerator']) || '/' || (p #>> array['figures', 'sessions.' || p_kpi, 'denominator']) end $$;
-- One figure of every part: "name above/below", in the order given.
create function pg_temp.parts(p jsonb, p_kpi text) returns text language sql immutable as $$
  select string_agg(coalesce(nullif(e.x ->> 'name', ''), e.x ->> 'key') || ' ' || pg_temp.of(e.x, p_kpi), ', ' order by e.n)
    from jsonb_array_elements(p -> 'parts') with ordinality e(x, n) $$;

-- ── the week ────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.of(pg_temp.fig(1, '2026-11-02', '2026-11-09'), 'fill_rate'), '39/52', 'thirty-nine places of fifty-two were taken');
select is(round(100.0 * 39 / 52, 1), 75.0, 'which is 75.0 %');
select is(pg_temp.of(pg_temp.fig(1, '2026-11-02', '2026-11-09'), 'attendance'), '36/38', 'thirty-six of thirty-eight came');
select is(pg_temp.of(pg_temp.fig(1, '2026-11-02', '2026-11-09'), 'no_shows'), '2/5', 'two did not come, in five classes');
select is(pg_temp.of(pg_temp.fig(1, '2026-11-02', '2026-11-09'), 'late_cancellations'), '1/5', 'one late cancellation left its place empty');
select is(pg_temp.of(pg_temp.fig(1, '2026-11-02', '2026-11-09'), 'waiting_length'), '2/5', 'two people still waited when their class began');
select is(pg_temp.fig(1, '2026-11-02', '2026-11-09') ->> 'sessions', '5', 'five classes were held; one called off, a draft and an appointment are none');
select is((select string_agg(f.offered || ':' || f.taken || ':' || f.came || ':' || f.not_come || ':' || f.late_not_refilled || ':' || f.waiting, ', ' order by f.starts_at)
             from public.session_kpi_facts(pg_temp.u(101), pg_temp.at('2026-11-02'), pg_temp.at('2026-11-09')) f),
  '12:10:9:1:0:0, 10:8:8:0:0:0, 12:9:8:0:1:0, 8:8:7:1:0:2, 10:4:4:0:0:0', 'each class stands as worked out by hand; a place taken again counts once');

-- ── the cuts add up ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.parts(pg_temp.fig(2, '2026-11-02', '2026-11-09', 'service'), 'fill_rate'), 'Pilates 16/18, Yoga 23/34', 'by service');
select is(pg_temp.parts(pg_temp.fig(2, '2026-11-02', '2026-11-09', 'room'), 'attendance'), 'Room A 21/22, Room B 15/16', 'by room');
select is(pg_temp.parts(pg_temp.fig(2, '2026-11-02', '2026-11-09', 'weekday'), 'fill_rate'), '1 10/12, 2 8/10, 3 9/12, 4 8/8, 5 4/10', 'by day of the week, Monday first');
select is(pg_temp.parts(pg_temp.fig(2, '2026-11-02', '2026-11-09', 'hour'), 'no_shows'), '9 1/3, 18 1/2', 'by hour of the start');
select is(pg_temp.parts(pg_temp.fig(4, '2026-11-02', '2026-11-09', 'practitioner'), 'fill_rate'), 'Ana 23/34, Ben 16/18', 'by teacher, for who may read the people');
select is((select sum((e #>> '{figures,sessions.fill_rate,numerator}')::int) || '/' || sum((e #>> '{figures,sessions.fill_rate,denominator}')::int)
             from jsonb_array_elements(pg_temp.fig(4, '2026-11-02', '2026-11-09', c) -> 'parts') e), '39/52', 'the parts add up to the whole: ' || c)
  from unnest(array['service', 'room', 'weekday', 'hour', 'practitioner']) c;
select is(pg_temp.of(pg_temp.fig(2, '2026-11-02', '2026-11-09', null, 'service', pg_temp.u(301)::text), 'fill_rate'), '23/34', 'one service alone is its part');
select is(pg_temp.parts(pg_temp.fig(2, '2026-11-02', '2026-11-09', 'weekday', 'service', pg_temp.u(302)::text), 'fill_rate'), '2 8/10, 4 8/8', 'and may be cut again');
select is(pg_temp.parts(pg_temp.fig(2, '2026-11-16', '2026-11-23', 'room'), 'fill_rate'), 'Room A 6/10, none 5/10', 'a class without a room stands in a part of its own');
select is(pg_temp.of(pg_temp.fig(2, '2026-11-16', '2026-11-23', null, 'room', 'none'), 'fill_rate'), '5/10', 'which can be asked alone');

-- ── the edges of a period ───────────────────────────────────────────────────────────────────────────────
select is(pg_temp.of(pg_temp.fig(1, '2026-10-19', '2026-10-26'), 'fill_rate'), '12/30', 'the half hour before midnight in Paris is of the week, midnight is not');
select is(pg_temp.of(pg_temp.fig(1, '2026-10-26', '2026-11-02'), 'fill_rate'), '2/10', 'midnight in Paris is of the next week, though it is still Sunday in UTC');
select is(pg_temp.parts(pg_temp.fig(1, '2026-10-19', '2026-10-26', 'hour'), 'fill_rate'), '9 11/20, 23 1/10', 'nine o''clock is nine o''clock on both sides of the change of the clocks');
select is(pg_temp.parts(pg_temp.fig(1, '2026-10-19', '2026-10-26', 'weekday'), 'fill_rate'), '6 6/10, 7 6/20', 'and the day is the day in Paris');

-- ── what is none, what is not recorded ──────────────────────────────────────────────────────────────────
select is(pg_temp.of(pg_temp.fig(1, '2026-11-23', '2026-11-30'), k), 'none', 'nothing offered is none, never 0: ' || k)
  from unnest(array['fill_rate', 'attendance', 'no_shows', 'late_cancellations', 'waiting_length']) k;
select is(pg_temp.fig(1, '2026-11-23', '2026-11-30') -> 'quality', '["not_applicable"]'::jsonb, 'and the answer says so');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-02', '2026-12-03'), 'fill_rate'), '3/10', 'a place is taken before anybody marks who came');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-02', '2026-12-03'), 'attendance') || ' ' || pg_temp.of(pg_temp.fig(1, '2026-12-02', '2026-12-03'), 'no_shows'), 'none none', 'who came is not known until it is marked');
select is(pg_temp.fig(1, '2026-12-02', '2026-12-03') -> 'reasons', '["attendance_open"]'::jsonb, 'and the answer says so too');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-01', '2026-12-02'), 'fill_rate') || ' ' || pg_temp.of(pg_temp.fig(1, '2026-12-01', '2026-12-02'), 'late_cancellations'),
  '4/3 0/1', 'a class overbooked by hand is more than full, and a late cancellation adds nothing to a full class');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-03', '2026-12-04'), 'fill_rate'), '4/10', 'a place the business took back after the start was taken at the start');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-03', '2026-12-04'), 'waiting_length'), '1/1', 'who left the waiting list after the start waited at the start, who left it before did not');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-04', '2026-12-05'), 'fill_rate') || ' ' || pg_temp.of(pg_temp.fig(1, '2026-12-04', '2026-12-05'), 'late_cancellations'),
  '4/10 1/1', 'one place given takes back one late cancellation, the one before it');
select is(pg_temp.of(pg_temp.fig(1, '2026-12-07', '2026-12-08'), 'fill_rate') || ' ' || pg_temp.of(pg_temp.fig(1, '2026-12-07', '2026-12-08'), 'late_cancellations'),
  '1/2 0/1', 'the person who moved up took the place of the late cancellation, whenever they had begun to wait');

-- ── teachers ────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.parts(pg_temp.fig(4, '2026-11-16', '2026-11-23', 'practitioner'), 'fill_rate'), 'Ana 11/20, Ben 6/10', 'a class given by two stands with both; who organises it is not its teacher');
select is(pg_temp.fig(4, '2026-11-16', '2026-11-23', 'practitioner') ->> 'parts_overlap', 'true', 'and the answer says that the parts overlap');
select is(pg_temp.fig(4, '2026-11-02', '2026-11-09', 'practitioner') ->> 'parts_overlap', 'false', 'where nobody shares a class they do not');
select is(pg_temp.of(pg_temp.fig(4, '2026-11-16', '2026-11-23'), 'fill_rate'), '11/20', 'the whole counts the shared class once');
select is(pg_temp.fig(2, '2026-11-02', '2026-11-09', 'practitioner') ->> 'refused', 'DKN01', 'without the right to the people no cut by teacher');
select is(pg_temp.fig(2, '2026-11-02', '2026-11-09', null, 'practitioner', pg_temp.u(501)::text) ->> 'refused', 'DKN01', 'no filter by teacher');
select is(pg_temp.rows(2, '2026-11-02', '2026-11-09', 'practitioner', pg_temp.u(501)::text) ->> 'refused', 'DKN01', 'no rows of a teacher');
select ok(pg_temp.rows(2, '2026-11-02', '2026-11-09')::text !~ 'Ana|Ben|teachers', 'and no teacher in the rows of the whole');

-- ── a group too small ───────────────────────────────────────────────────────────────────────────────────
-- Cleo had two customers. Ana's eight are shown; the whole less Ana is sixteen less eight, which is Cleo and Ben together.
select is(pg_temp.parts(pg_temp.fig(4, '2026-11-09', '2026-11-16', 'practitioner'), 'fill_rate'), 'Ana 8/10', 'Cleo is withheld, and Ben with her: alone she would be the whole less the others');
select is(pg_temp.of(pg_temp.fig(4, '2026-11-09', '2026-11-16', 'practitioner') -> 'others', 'fill_rate'), '8/20', 'the two together stand as the others, so the parts still add up');
select is((pg_temp.fig(4, '2026-11-09', '2026-11-16', null, 'practitioner', pg_temp.u(t)::text) - 'computed_at') @> '{"sessions": null, "figures": {}, "parts": [], "quality": ["unavailable"], "reasons": ["group_too_small"]}', true,
  'neither can be asked alone: ' || t) from unnest(array[502, 503]) t;
select is(pg_temp.of(pg_temp.fig(4, '2026-11-09', '2026-11-16', null, 'practitioner', pg_temp.u(501)::text), 'fill_rate'), '8/10', 'Ana can');
select is(pg_temp.parts(pg_temp.fig(4, '2026-11-09', '2026-11-16', 'practitioner', 'service', pg_temp.u(302)::text), 'fill_rate'), null, 'nor through the service the two give');
select ok(pg_temp.rows(4, '2026-11-09', '2026-11-16', 'practitioner', pg_temp.u(503)::text) @> '{"rows": [], "withheld": true}', 'the rows of the small group are withheld');
select is((select string_agg(coalesce(r #>> '{teachers,0,name}', '-') || ' ' || (r ->> 'teachers_withheld'), ', ' order by r ->> 'starts_at')
             from jsonb_array_elements(pg_temp.rows(4, '2026-11-09', '2026-11-16') -> 'rows') r), 'Ana false, - true, - true', 'and the rows of the whole name neither of the two');
select is(jsonb_array_length(pg_temp.rows(4, '2026-11-09', '2026-11-16', 'practitioner', 'others') -> 'rows'), 2, 'the rows behind the others are both their classes');

select is(jsonb_array_length(pg_temp.fig(4, '2026-10-26', '2026-11-02', 'practitioner') -> 'parts') || ' ' || (pg_temp.fig(4, '2026-10-26', '2026-11-02', 'practitioner') -> 'others')::text,
  '0 null', 'a teacher alone with two customers is not answered under the name of the others either');
select ok(pg_temp.rows(4, '2026-10-26', '2026-11-02', 'practitioner', 'others') @> '{"rows": [], "withheld": true}', 'nor in the rows');

-- ── the rows ────────────────────────────────────────────────────────────────────────────────────────────
select is((select sum((r ->> 'taken')::int) || '/' || sum((r ->> 'offered')::int) from jsonb_array_elements(pg_temp.rows(4, '2026-11-02', '2026-11-09') -> 'rows') r), '39/52', 'the rows add up to the figure');
select ok(pg_temp.rows(1, '2026-11-02', '2026-11-09')::text !~ ('Secret|' || pg_temp.u(1001)::text), 'no customer stands in them');
do $$ begin perform pg_temp.as_user(2); end $$;
select is((with a as (select public.kpi_session_rows_v1(pg_temp.u(101), pg_temp.at('2026-11-02'), pg_temp.at('2026-11-09'), p_limit => 3) x),
                b as (select public.kpi_session_rows_v1(pg_temp.u(101), pg_temp.at('2026-11-02'), pg_temp.at('2026-11-09'), p_limit => 3,
                       p_after_starts => (a.x #>> '{next,starts_at}')::timestamptz, p_after_id => (a.x #>> '{next,id}')::uuid) x from a)
           select jsonb_array_length(a.x -> 'rows') || ' ' || jsonb_array_length(b.x -> 'rows') || ' ' || coalesce(b.x ->> 'next', 'end') from a, b), '3 2 end', 'they come page by page');

-- ── who may read ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.fig(3, '2026-11-02', '2026-11-09') ->> 'refused', '42501', 'without the right to the analytics nothing');
select is(pg_temp.rows(3, '2026-11-02', '2026-11-09') ->> 'refused', '42501', 'and no rows');
select is(pg_temp.fig(1, '2026-11-02', '2026-11-09', p_extra => '{"client_id": "assistant"}') ->> 'refused', '42501', 'an assistant is refused');
select is(pg_temp.rows(1, '2026-11-02', '2026-11-09', p_extra => '{"client_id": "assistant"}') ->> 'refused', '42501', 'and gets no rows');
select is(pg_temp.fig(5, '2026-11-02', '2026-11-09') ->> 'refused', '42501', 'another business reads nothing');
select ok(not has_function_privilege('authenticated', 'public.session_kpi_facts(uuid, timestamptz, timestamptz)', 'execute'), 'nobody asks for the facts themselves');

-- ── through the batch ───────────────────────────────────────────────────────────────────────────────────
-- The five in one question as "metric above/below", or the code each was answered with.
create function pg_temp.batch(n int, p_function boolean, p_more jsonb default '{}') returns text language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.as_user(n);
  v := public.bi_query_batch_v1(pg_temp.u(101), (select jsonb_agg(jsonb_build_object('request_key', k, 'metric_id', 'sessions.' || k, 'metric_version', 1,
    'from', pg_temp.at('2026-11-02'), 'to', pg_temp.at('2026-11-09')) || p_more || case when p_function then '{"function": "kpi_sessions"}'::jsonb else '{}' end order by k)
    from unnest(array['fill_rate', 'attendance', 'no_shows', 'late_cancellations', 'waiting_length']) k));
  return (select string_agg((r ->> 'request_key') || ' ' || coalesce(pg_temp.of(r -> 'result', r ->> 'request_key'), r ->> 'code'), ', ' order by r ->> 'request_key') from jsonb_array_elements(v -> 'results') r);
exception when others then return sqlstate;
end $$;
select is(pg_temp.batch(2, true), 'attendance 36/38, fill_rate 39/52, late_cancellations 1/5, no_shows 2/5, waiting_length 2/5', 'the batch answers the exact days');
select is(pg_temp.batch(2, false), 'attendance 0A000, fill_rate 0A000, late_cancellations 0A000, no_shows 0A000, waiting_length 0A000', 'an app that does not name the function is told that it is unsupported');
select is(pg_temp.batch(2, true, jsonb_build_object('filter_by', 'room', 'filter_value', pg_temp.u(402))), 'attendance 15/16, fill_rate 16/18, late_cancellations 0/2, no_shows 1/2, waiting_length 2/2', 'with a filter');
select is(pg_temp.batch(2, true, '{"cut": "practitioner"}'), '42501', 'a cut by teacher refuses the batch of who may not read the people');
select is(pg_temp.batch(2, true, '{"cut": "customer"}'), 'attendance DKO14, fill_rate DKO14, late_cancellations DKO14, no_shows DKO14, waiting_length DKO14', 'an unknown cut is told as such');

select is(pg_temp.batch(2, true, jsonb_build_object('filter_by', 'practitioner', 'filter_value', pg_temp.u(501))), '42501', 'and so does a filter by one');
select is(pg_temp.batch(4, true, jsonb_build_object('filter_by', 'practitioner', 'filter_value', pg_temp.u(501))), 'attendance 21/22, fill_rate 23/34, late_cancellations 1/3, no_shows 1/3, waiting_length 0/3', 'who may read them has one teacher''s week');
select is(pg_temp.fig(1, '2020-01-01', '2026-11-09') ->> 'refused', 'DKO14', 'a period of years is refused');

-- ── in a saved report ───────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(d, ', ') from unnest(array['service', 'room', 'weekday', 'hour', 'practitioner', 'level', 'resource']) d
            where not public.bi_report_filters_valid(jsonb_build_array(jsonb_build_object('dimension', d, 'operator', 'eq', 'value', 'x')))),
  null, 'a report may be saved with each of the five filters, and with those it had');
select ok(not public.bi_report_filters_valid('[{"dimension": "customer", "operator": "eq", "value": "x"}]'), 'but not with a customer');

-- ── the past follows its records, and the function can be off ───────────────────────────────────────────
update public.session_bookings set state = 'attended' where session_id = pg_temp.u(701) and state = 'no_show';
select is(pg_temp.of(pg_temp.fig(1, '2026-11-02', '2026-11-09'), 'attendance'), '37/38', 'attendance corrected later changes the figure of the past week');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.fig(1, '2026-11-02', '2026-11-09') ->> 'refused', 'DKN01', 'nothing while the business has no classes');

select * from finish();
rollback;
