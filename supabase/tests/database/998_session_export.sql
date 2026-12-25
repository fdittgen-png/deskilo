-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The export of the figures of the classes: one teacher's exact week as the analysis shows it, refused to who may not
-- see people or may not export, and without a number for a teacher with few customers. The classes are those of
-- 993_session_kpis.sql: in the week from Monday 2 November 2026 Ana has 23 of 34 places taken; Cleo has two customers
-- in the week from Monday 9 November.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000998' || lpad(n::text, 5, '0'))::uuid $$;
-- A time of the wall clock in Paris.
create function pg_temp.at(p_local timestamp) returns timestamptz language sql immutable as $$ select p_local at time zone 'Europe/Paris' $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'export' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"workspaceOverview": true, "workspaceStatus": true, "services": true, "sessions": true, "sessionPasses": true, "customRoles": true, "dataExport": true}'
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
  (pg_temp.u(252), pg_temp.u(101), 'analyst', array['viewAnalytics', 'viewRoster', 'exportData']),
  (pg_temp.u(253), pg_temp.u(101), 'desk', array['viewRoster', 'viewPersonalData']),
  (pg_temp.u(254), pg_temp.u(101), 'lead', array['viewAnalytics', 'viewRoster', 'viewPersonalData', 'exportData']);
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

-- What the person n is answered for one figure of a teacher (or of everybody) in an export, or the code of the refusal.
create function pg_temp.export(n int, p_metric text, p_from date, p_to date, p_teacher int default null) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(n);
  return public.bi_export_snapshot_v1(pg_temp.u(101), jsonb_build_array(jsonb_build_object(
    'request_key', 'r0', 'metric_id', p_metric, 'metric_version', 1, 'function', 'kpi_sessions',
    'from', pg_temp.at(p_from::timestamp), 'to', pg_temp.at(p_to::timestamp))
    || case when p_teacher is null then '{}'::jsonb else jsonb_build_object(
      'cut', 'practitioner', 'filter_by', 'practitioner', 'filter_value', pg_temp.u(p_teacher)) end), null, null, 'csv')
    #> '{results,0,result}';
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;

select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-02', '2026-11-09', 501) #>> '{figures,sessions.fill_rate,numerator}', '23',
          'the export of one teacher''s week holds that teacher''s places');
select is(pg_temp.export(4, 'sessions.attendance', '2026-11-02', '2026-11-09', 501) -> 'figures',
          (select p -> 'figures' from jsonb_array_elements(pg_temp.fig(4, '2026-11-02', '2026-11-09', 'practitioner') -> 'parts') p
            where p ->> 'key' = pg_temp.u(501)::text),
          'and all five figures of the row of the analysis, under whichever of them it is asked');
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-02', '2026-11-09', 501) #>> '{parts,0,name}', 'Ana', 'with the teacher''s name');
select is(pg_temp.export(2, 'sessions.fill_rate', '2026-11-02', '2026-11-09') #>> '{figures,sessions.fill_rate,numerator}', '39',
          'who may not see people exports the whole');
select is(pg_temp.export(2, 'sessions.fill_rate', '2026-11-02', '2026-11-09', 501), '{"refused": "42501"}', 'and is refused one teacher');
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-09', '2026-11-16', 503) -> 'figures', '{}', 'a teacher with few customers has no figure');
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-09', '2026-11-16', 503) -> 'parts', '[]', 'and stands in no part');

update public.workspace_roles set permissions = array_remove(permissions, 'viewPersonalData') where id = pg_temp.u(254);
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-02', '2026-11-09', 501), '{"refused": "42501"}', 'the right to people taken away refuses the next export');
update public.workspace_roles set permissions = array_remove(permissions, 'exportData') where id = pg_temp.u(254);
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-02', '2026-11-09'), '{"refused": "42501"}', 'and so does the right to export');

select * from finish();
rollback;
