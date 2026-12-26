-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The export of the figures of the classes: one teacher's exact week as the analysis shows it, refused to who may not
-- see people or may not export, and without a number for a teacher with few customers; and the three amounts of the
-- classes, equal to their figure, refused without the right to the finances. The classes are those of
-- 993_session_kpis.sql: in the week from Monday 2 November 2026 Ana has 23 of 34 places taken; Cleo has two customers
-- in the week from Monday 9 November.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000998' || lpad(n::text, 5, '0'))::uuid $$;
-- A time of the wall clock in Paris.
create function pg_temp.at(p_local timestamp) returns timestamptz language sql immutable as $$ select p_local at time zone 'Europe/Paris' $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'export' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"workspaceOverview": true, "workspaceStatus": true, "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "customRoles": true, "dataExport": true}'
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
  -- a week in which Cleo has two customers, Ben six and Ana eight
  perform pg_temp.class(721, '2026-11-09 09:00', 301, 401, '{501}', 10); perform pg_temp.people(721, 1, 8, 'attended');
  perform pg_temp.class(722, '2026-11-10 09:00', 302, 402, '{502}', 10); perform pg_temp.people(722, 1, 6, 'attended');
  perform pg_temp.class(723, '2026-11-11 09:00', 302, 402, '{503}', 10); perform pg_temp.people(723, 1, 2, 'attended');
end $$;

-- A day of this business's own calendar, and a time of its wall clock on it.
create function pg_temp.day(p_days int, p_time time default '00:00') returns timestamp language sql stable as $$
  select (public.workspace_today(pg_temp.u(101)) + p_days) + p_time $$;
-- The place of a customer in a class, paid by an invoice of its own on the eve of the class.
create function pg_temp.settle(p_class int, p_n int, p_inv int, p_minor int) returns void language sql as $$
  insert into public.invoices (id, workspace_id, company_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at)
  select pg_temp.u(p_inv), s.workspace_id, s.company_id, pg_temp.u(201), pg_temp.u(201), 'X-' || p_inv, 'Classes',
         jsonb_build_array(jsonb_build_object('amount_cents', p_minor, 'commercial', jsonb_build_object(
           'line_id', pg_temp.u(p_inv + 50000), 'amounts', jsonb_build_object('gross_minor', p_minor::text)))),
         p_minor, 'EUR', 'Somebody', 'Studio', 'Owner', 'sig', s.starts_at - interval '1 day'
    from public.sessions s where s.id = pg_temp.u(p_class);
  update public.session_bookings set paid_kind = 'invoice', paid_ref = pg_temp.u(p_inv)
   where session_id = pg_temp.u(p_class) and member_id = pg_temp.u(1000 + p_n) $$;
-- What was sold, twenty days ago: ten places of Ana's Yoga at 20.00 and, the day after, eight of Ben's Pilates at 15.00.
do $$ begin
  perform pg_temp.class(771, pg_temp.day(-20, '09:00'), 301, 401, '{501}', 12); perform pg_temp.people(771, 1, 10, 'attended');
  perform pg_temp.class(772, pg_temp.day(-19, '11:00'), 302, 402, '{502}', 12); perform pg_temp.people(772, 1, 8, 'attended');
end $$;
set local session_replication_role = origin;
-- paid with the triggers on: they write what each place was sold for
do $$ begin
  perform pg_temp.settle(771, n, 3000 + n, 2000) from generate_series(1, 10) n;
  perform pg_temp.settle(772, n, 3100 + n, 1500) from generate_series(1, 8) n;
end $$;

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

-- ── the three amounts ──
-- What the person n is answered for the amounts named, over the week that holds both classes, or the code of the refusal.
create function pg_temp.amounts(n int, p_metrics text[], p_by text default null, p_value text default null, p_report uuid default null) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(n);
  return public.bi_export_snapshot_v1(pg_temp.u(101), (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'request_key', m, 'metric_id', m, 'metric_version', 1, 'function', 'kpi_session_sales',
             'from', pg_temp.at(pg_temp.day(-21)), 'to', pg_temp.at(pg_temp.day(-14)), 'filter_by', p_by, 'filter_value', p_value)) order by o)
      from unnest(p_metrics) with ordinality x(m, o)), p_report, case when p_report is not null then 1 end, 'csv') -> 'results';
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
-- The answer of the figure itself to the same question.
create function pg_temp.asked(n int, p_by text default null, p_value text default null) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(n);
  return public.kpi_session_sales(pg_temp.u(101), pg_temp.at(pg_temp.day(-21)), pg_temp.at(pg_temp.day(-14)), null, p_by, p_value);
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
create function pg_temp.three() returns text[] language sql immutable as $$
  select array['sessions.sales_invoiced', 'sessions.sales_received', 'sessions.value'] $$;

select is(pg_temp.amounts(4, pg_temp.three()), '{"refused": "42501"}', 'without the right to the finances the three amounts are refused');
select is(pg_temp.amounts(4, array['sessions.value']), '{"refused": "42501"}', 'and so is one of them');
update public.workspace_roles set permissions = permissions || array['viewFinances'] where id = pg_temp.u(254);
select is((select array_agg(((r -> 'result') - 'computed_at') = (pg_temp.asked(4) - 'computed_at')) from jsonb_array_elements(pg_temp.amounts(4, pg_temp.three())) r),
          '{t,t,t}', 'with it each of the three holds the very answer of the figure for the same week');
select is((select array_agg(r #>> '{result,currencies,0,value_minor}') from jsonb_array_elements(pg_temp.amounts(4, pg_temp.three())) r),
          '{32000,32000,32000}', 'ten places at 20.00 and eight at 15.00 are worth 320.00');
select is(pg_temp.amounts(4, pg_temp.three()) #>> '{0,result,currencies,0,invoiced_minor}', '32000', 'and as much was invoiced');
select is((select array_agg(((r -> 'result') - 'computed_at') = (pg_temp.asked(4, f.by, f.value) - 'computed_at'))
             from (values ('practitioner', pg_temp.u(501)::text), ('service', pg_temp.u(302)::text), ('hour', '9')) f(by, value),
                  jsonb_array_elements(pg_temp.amounts(4, pg_temp.three(), f.by, f.value)) r),
          '{t,t,t,t,t,t,t,t,t}', 'under a teacher, a service or an hour as well');
select is(pg_temp.amounts(4, array['sessions.value'], 'practitioner', pg_temp.u(501)::text) #>> '{0,result,currencies,0,value_minor}', '20000',
          'one teacher''s ten places are worth 200.00');
select is(pg_temp.amounts(4, array['sessions.value'], 'service', pg_temp.u(302)::text) #>> '{0,result,currencies,0,value_minor}', '12000',
          'one service''s eight places 120.00');

-- a saved report of one amount
insert into public.bi_views (id, workspace_id, user_id, scope, name, definition)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(4), 'private', 'Invoiced',
        jsonb_build_object('v', 2, 'reportFilters', '[]'::jsonb,
          'period', jsonb_build_object('mode', 'relative', 'grain', 'month', 'offset', 0),
          'pages', jsonb_build_array(jsonb_build_object('id', 'p1', 'title', 'Classes', 'filters', '[]'::jsonb,
            'visuals', jsonb_build_array(jsonb_build_object(
              'id', 'v1', 'type', 'kpi', 'metricId', 'sessions.sales_invoiced', 'metricVersion', 1,
              'layout', jsonb_build_object('order', 0, 'span', 6, 'height', 2)))))));
select is(pg_temp.amounts(4, array['sessions.sales_invoiced'], null, null, pg_temp.u(801)) #>> '{0,result,currencies,0,invoiced_minor}', '32000',
          'a saved report exports the amount it holds');
select is(pg_temp.amounts(4, array['sessions.sales_invoiced', 'sessions.value'], null, null, pg_temp.u(801)), '{"refused": "42501"}',
          'and is refused an amount it does not hold');
update public.workspace_roles set permissions = array_remove(permissions, 'viewFinances') where id = pg_temp.u(254);
select is(pg_temp.amounts(4, array['sessions.sales_invoiced'], null, null, pg_temp.u(801)), '{"refused": "42501"}',
          'the right to the finances taken away refuses the saved report too');

update public.workspace_roles set permissions = array_remove(permissions, 'viewPersonalData') where id = pg_temp.u(254);
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-02', '2026-11-09', 501), '{"refused": "42501"}', 'the right to people taken away refuses the next export');
update public.workspace_roles set permissions = array_remove(permissions, 'exportData') where id = pg_temp.u(254);
select is(pg_temp.export(4, 'sessions.fill_rate', '2026-11-02', '2026-11-09'), '{"refused": "42501"}', 'and so does the right to export');

select * from finish();
rollback;
