-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A change of the timetable and the classes of the day it is made on. It is Wednesday 12 March 2031, eight in the evening where the
-- business is. A class that has begun, given this morning or running just now, stays as it was, whatever is planned and whatever is
-- answered for the booked ones (keep, move, cancel): its hour, its teacher, its people, their passes and what the teacher earns. The
-- dates to come follow. A class still to come is not moved to an hour that is over, and none is made for one. The answer names each
-- class that stays, and why. One date of its own is refused in both cases before anything is written. Rolled back.
begin;
select plan(74);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001570' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the Wednesday the whole file is about, and the dates given after it
create function pg_temp.d(n int default 0) returns date language sql immutable as $$ select date '2031-03-12' + 7 * n $$;
-- the hour it is for the business on that Wednesday
create function pg_temp.at(p_time time) returns void language sql as $$
  select set_config('deskilo.clock', pg_temp.u(101) || '='
    || extract(epoch from (pg_temp.d() + p_time) at time zone 'Europe/Paris') || '|', true)
$$;
-- a statement as the owner; its error with detail and hint, or its value
create function pg_temp.run(p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || coalesce(' @' || nullif(h, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the entry n as the app writes it whole, with p_over in its place
create function pg_temp.entry(n int, p_over jsonb, p_booked text default 'keep') returns jsonb language sql stable as $$
  select jsonb_build_object('kind', 'entry', 'entry_id', e.id, 'expected_revision', e.revision, 'booked', p_booked, 'entry',
           jsonb_build_object('service_id', e.service_id, 'practitioner_id', e.practitioner_id, 'room_id', e.room_id,
           'course_series_id', e.course_series_id, 'weekday', e.weekday, 'starts_local', to_char(e.starts_local, 'HH24:MI'),
           'duration_minutes', e.duration_minutes, 'buffer_before_minutes', 0, 'buffer_after_minutes', 0, 'capacity', e.capacity,
           'valid_from', e.valid_from, 'valid_until', e.valid_until, 'dst_policy', 'earlier', 'retired', false) || p_over)
    from public.session_timetable_entries e where e.id = pg_temp.u(n)
$$;
-- one date of the entry n as the app writes it
create function pg_temp.dated(n int, p_day date, p_change jsonb, p_booked text default 'keep') returns jsonb language sql stable as $$
  select jsonb_build_object('kind', 'exception', 'entry_id', e.id, 'expected_revision', e.revision, 'recurrence_date', p_day,
                            'change', p_change, 'booked', p_booked)
    from public.session_timetable_entries e where e.id = pg_temp.u(n)
$$;
-- one change, or several, published by the owner
create function pg_temp.publish(p_items jsonb) returns text language sql as $$
  select pg_temp.run(format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'plan', %L::jsonb) ->> 'set_id')::uuid, 1, %L)::text$s$,
    case when jsonb_typeof(p_items) = 'array' then p_items else jsonb_build_array(p_items) end, gen_random_uuid()))
$$;
create function pg_temp.id(n int, p_day date default pg_temp.d()) returns uuid language sql stable as $$
  select id from public.sessions where entry_id = pg_temp.u(n) and recurrence_date = p_day
$$;
-- a class as it stands with its people: state, hour, teacher, room, places, price, change and every booking with what paid for it
create function pg_temp.class(n int, p_day date default pg_temp.d()) returns text language sql stable as $$
  select concat_ws(' ', s.state, s.state_reason, to_char(s.starts_at at time zone 'Europe/Paris', 'DD.MM. HH24:MI'), p.display_name,
           r.name, s.capacity, coalesce(s.offered_price_minor::text, 'free'), 'r' || s.revision,
           (select string_agg(b.state || '/' || coalesce(b.paid_kind, 'unpaid') || '/' || coalesce(x.state, 'no use'), ',' order by b.member_id)
              from public.session_bookings b left join public.session_entitlement_uses x on x.booking_id = b.id where b.session_id = s.id))
    from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
    left join public.session_rooms r on r.id = s.room_id
   where s.entry_id = pg_temp.u(n) and s.recurrence_date = p_day
$$;
-- the state and the hour alone
create function pg_temp.hour(n int, p_day date default pg_temp.d()) returns text language sql stable as $$
  select state || ' ' || to_char(starts_at at time zone 'Europe/Paris', 'DD.MM. HH24:MI') from public.sessions
   where entry_id = pg_temp.u(n) and recurrence_date = p_day
$$;
-- the classes an answer names as staying: the entry's number, the day, the hour and why
create function pg_temp.begun(p_answer text) returns text language sql stable as $$
  select coalesce(string_agg(concat_ws(' ', coalesce(right(s.entry_id::text, 3), 'none'), b.value ->> 'date',
                    to_char((b.value ->> 'starts_at')::timestamptz at time zone 'Europe/Paris', 'HH24:MI'), b.value ->> 'reason'), ', '
                    order by b.ordinality), 'nobody')
    from jsonb_array_elements(case when p_answer like '{%' then p_answer::jsonb -> 'begun' end) with ordinality b
    left join public.sessions s on s.id = (b.value ->> 'session_id')::uuid
$$;
create function pg_temp.passes() returns text language sql stable as $$
  select string_agg(sessions_left::text, ' ' order by member_id) from public.session_entitlements where workspace_id = pg_temp.u(101)
$$;
create function pg_temp.told() returns int language sql stable as $$
  select count(*)::int from public.session_notices where workspace_id = pg_temp.u(101)
$$;
-- what the teachers earn for that Wednesday up to now: class by class, the hour, who came and the fee
create function pg_temp.fees() returns text language sql stable as $$
  select string_agg(concat_ws(' ', right(s.entry_id::text, 3), to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), f.outcome,
                              f.booked, f.attended, f.fee_minor), ', ' order by s.entry_id)
    from public.session_fee_sessions(jsonb_populate_record(null::public.session_fee_statements, jsonb_build_object(
           'id', pg_temp.u(999), 'workspace_id', pg_temp.u(101), 'supplier_id', pg_temp.u(351), 'state', 'draft', 'currency', 'EUR',
           'period_start', '2031-03-12', 'period_end', '2031-03-13'))) f
    join public.sessions s on s.id = f.session_id
   where f.starts_at <= public.business_now(pg_temp.u(101))
$$;
-- every date of the timetable as it is written, to see that nothing was
create function pg_temp.written() returns text language sql stable as $$
  select md5(string_agg(s::text, '|' order by s.id)) from public.sessions s where s.workspace_id = pg_temp.u(101)
$$;
-- the exceptions and the revision of the entry n
create function pg_temp.plan_of(n int) returns text language sql stable as $$
  select 'r' || e.revision || ' ' || (select count(*) from public.session_timetable_exceptions x where x.entry_id = e.id)
    from public.session_timetable_entries e where e.id = pg_temp.u(n)
$$;
create temp table kept (k text primary key, v text) on commit drop;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$ begin delete from public.push_config; perform pg_temp.at('07:00'); end $setup$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'begun1576-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio begun', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "sessionNotices": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 3) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(303), pg_temp.u(101), 'Beginners', 9000, 60, 'course', 12, 'on_site');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(351), pg_temp.u(101), '1', 'The teachers');
-- a teacher and a room for each entry, 21 and 22 to change to; all of them are paid 25.00 a class
insert into public.session_rooms (id, workspace_id, name, kind, capacity)
select pg_temp.u(400 + n), pg_temp.u(101), 'R' || n, 'studio', 12 from generate_series(1, 22) n;
insert into public.session_practitioners (id, workspace_id, display_name)
select pg_temp.u(500 + n), pg_temp.u(101), 'T' || n from generate_series(1, 22) n;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(500 + n), pg_temp.u(s) from generate_series(1, 22) n, unnest(array[301, 303]) s;
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from)
select pg_temp.u(600 + n), pg_temp.u(101), pg_temp.u(500 + n), 'contractor', '2031-01-01' from generate_series(1, 22) n;
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
select pg_temp.u(600 + n), pg_temp.u(101), pg_temp.u(351) from generate_series(1, 22) n;
insert into public.session_fee_rules (workspace_id, engagement_id, basis, amount_minor, currency, valid_from)
select pg_temp.u(101), pg_temp.u(600 + n), 'session', 2500, 'EUR', '2031-01-01' from generate_series(1, 22) n;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(303), 'Course ' || n, 4 from unnest(array[651, 652]) n;
-- the classes of that Wednesday: 1 to 3, 5 and 8 to 11 given in the morning, 4 and 12 running at eight, 6, 7, 13 and 14 later in the evening
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
  starts_local, duration_minutes, capacity, valid_from)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(case when series is null then 301 else 303 end), pg_temp.u(500 + n), pg_temp.u(400 + n),
       pg_temp.u(series), 3, t::time, 60, 12, pg_temp.d()
  from (values (1, '08:00', null::int), (2, '09:00', null), (3, '10:00', null), (4, '19:30', null), (5, '08:30', null), (6, '21:00', null),
               (7, '21:30', null), (8, '09:30', 651), (9, '10:30', null), (10, '11:00', null), (11, '11:30', 652), (12, '20:00', null),
               (13, '21:00', null), (14, '21:00', null)) e(n, t, series);
do $gen$ begin
  perform public.session_generate(pg_temp.u(700 + n), pg_temp.d(5)) from generate_series(1, 14) n;
end $gen$;
-- members 2 and 3 each have a pass of ten and are booked in every class of the day with it
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Fifty', 50, 180, '{}', 60000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
                                         source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(950 + n), pg_temp.u(101), pg_temp.u(200 + n), pg_temp.u(901),
       '{"kind": "session_pass", "name": "Fifty", "sessions": 50, "validity_days": 180, "category_ids": []}', 36, '2031-01-01', '2031-06-30',
       'active', 'grant', pg_temp.u(201), 'welcome' from generate_series(2, 3) n;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state)
select pg_temp.u(1000 + 20 * m + n), pg_temp.u(101), pg_temp.id(700 + n), pg_temp.u(200 + m), 'booked'
  from generate_series(1, 14) n, generate_series(2, 3) m;
insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
select pg_temp.u(101), pg_temp.u(950 + m), pg_temp.u(1000 + 20 * m + n), pg_temp.d(), 1 from generate_series(1, 14) n, generate_series(2, 3) m;
update public.session_bookings b set paid_kind = 'session_entitlement', paid_ref = x.id
  from public.session_entitlement_uses x where x.booking_id = b.id and b.workspace_id = pg_temp.u(101);
-- one of the two is marked as here this morning
update public.session_bookings set state = 'attended' where id = pg_temp.u(1041);
do $evening$ begin perform pg_temp.at('20:00'); end $evening$;
insert into kept values ('fees', pg_temp.fees()), ('told', pg_temp.told()::text);
insert into kept select 'class ' || n, pg_temp.class(700 + n) from generate_series(1, 14) n;
create function pg_temp.kept(p_k text) returns text language sql stable as $$ select v from pg_temp.kept where k = p_k $$;
select is(pg_temp.kept('class 1'), 'scheduled 12.03. 08:00 T1 R1 12 1500 r1 attended/session_entitlement/used,booked/session_entitlement/used',
          'in the evening the class of this morning is written as planned still, with two people and what paid for each');
select matches(pg_temp.kept('fees'), '^701 08:00 held 2 1 2500, 702 09:00 held 2 0 2500, ', 'and its teacher earns it');

-- ── nothing changed, nothing named ────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('written', pg_temp.written());
select is(public.session_generate(pg_temp.u(701), pg_temp.d(5)) -> 'begun', '[]', 'a run that changes nothing names no class');
select is(pg_temp.written(), pg_temp.kept('written'), 'and writes none');

-- ── another hour, the booked ones called off ──────────────────────────────────────────────────────────────────────────
insert into kept values ('another hour', pg_temp.publish(pg_temp.entry(701, '{"starts_local": "19:00"}', 'cancel')));
select is(pg_temp.class(701), pg_temp.kept('class 1'), 'the class of this morning stays, with its two people and what paid for them');
select is(pg_temp.passes(), '36 36', 'nothing comes back to a pass');
select is(pg_temp.told()::text, pg_temp.kept('told'), 'nobody is told of it');
select is(pg_temp.hour(701, pg_temp.d(1)), 'scheduled 19.03. 19:00', 'next week it is at seven in the evening');
select is(pg_temp.kept('another hour')::jsonb -> 'called_off', '[]', 'the answer calls no class off');
select is(pg_temp.begun(pg_temp.kept('another hour')), '701 2031-03-12 08:00 has_begun', 'and names the class that stays');
select is(pg_temp.kept('another hour')::jsonb -> 'begun' -> 0 ->> 'service_id', pg_temp.u(301)::text, 'with its service');

-- ── off the timetable ─────────────────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('off', pg_temp.publish(pg_temp.entry(702, '{"retired": true}', 'cancel')));
select is(pg_temp.class(702), pg_temp.kept('class 2'), 'a class taken off the timetable was given this morning');
select is(pg_temp.hour(702, pg_temp.d(1)), 'cancelled 19.03. 09:00', 'and is not given next week');
select is(pg_temp.begun(pg_temp.kept('off')), '702 2031-03-12 09:00 has_begun', 'the answer names it');
insert into kept values ('weekday', pg_temp.publish(pg_temp.entry(709, '{"weekday": 4}', 'cancel')));
select is(pg_temp.class(709), pg_temp.kept('class 9'), 'nor does a class given on Thursdays from now on lose its Wednesday');
select is(pg_temp.hour(709, pg_temp.d() + 1) || ', ' || pg_temp.hour(709, pg_temp.d(1)),
          'scheduled 13.03. 10:30, cancelled 19.03. 10:30', 'tomorrow is the first Thursday');

-- ── the other two answers, and a class running just now ───────────────────────────────────────────────────────────────
insert into kept values ('keep', pg_temp.publish(pg_temp.entry(703, jsonb_build_object('practitioner_id', pg_temp.u(521)), 'keep')));
select is(pg_temp.class(703), pg_temp.kept('class 3'), 'keep: the class of this morning was given by its teacher');
select is(pg_temp.kept('keep')::jsonb -> 'kept', '[]', 'it is not among the booked classes kept');
select is(pg_temp.begun(pg_temp.kept('keep')), '703 2031-03-12 10:00 has_begun', 'but among those that have begun');
select matches(pg_temp.class(703, pg_temp.d(1)), '10:00 T21 ', 'next week the other one gives it');
insert into kept values ('move', pg_temp.publish(pg_temp.entry(704,
  jsonb_build_object('starts_local', '22:00', 'room_id', pg_temp.u(422), 'capacity', 8), 'move')));
select is(pg_temp.class(704), pg_temp.kept('class 4'), 'move: a class running just now keeps its hour, its room and its places');
select is(pg_temp.told()::text, pg_temp.kept('told'), 'its people are told of no other hour');
select is(pg_temp.begun(pg_temp.kept('move')), '704 2031-03-12 19:30 has_begun', 'the answer names it');
select matches(pg_temp.class(704, pg_temp.d(1)), '22:00 T4 R22 8 ', 'the dates to come follow');
select is(pg_temp.begun(pg_temp.publish(pg_temp.entry(712, '{"starts_local": "21:15"}', 'move'))) || ', ' || pg_temp.hour(712),
          '712 2031-03-12 20:00 has_begun, scheduled 12.03. 20:00', 'a class that starts this very minute has begun');

-- ── a day the business closes ─────────────────────────────────────────────────────────────────────────────────────────
insert into public.closure_days (workspace_id, day, reason) values (pg_temp.u(101), pg_temp.d(), 'Water in the house');
insert into kept values ('closed', public.session_generate(pg_temp.u(710), pg_temp.d(5), 'cancel')::text);
select is(pg_temp.class(710), pg_temp.kept('class 10'), 'the day is closed in the evening: the class of this morning was given');
select is(pg_temp.begun(pg_temp.kept('closed')), '710 2031-03-12 11:00 has_begun', 'the answer names it');
select is(public.session_generate(pg_temp.u(714), pg_temp.d(5), 'cancel') ->> 'cancelled', '1', 'the class of tonight is called off');

-- ── a course ──────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(public.session_generate(pg_temp.u(711), pg_temp.d(8), 'cancel') ->> 'made', '0', 'the course counts the session given that day');
select is((select count(*)::int from public.sessions where entry_id = pg_temp.u(711) and state = 'scheduled'), 4, 'and has its four');
delete from public.closure_days where workspace_id = pg_temp.u(101);
select is(pg_temp.begun(pg_temp.publish(pg_temp.entry(708, '{"starts_local": "18:30"}', 'cancel'))), '708 2031-03-12 09:30 has_begun',
          'a course given at another hour from now on: its first session stays');
select is(pg_temp.class(708), pg_temp.kept('class 8'), 'with its people');
select is((select string_agg(to_char(starts_at at time zone 'Europe/Paris', 'DD.MM. HH24:MI'), ', ' order by starts_at)
             from public.sessions where entry_id = pg_temp.u(708) and state = 'scheduled'),
          '12.03. 09:30, 19.03. 18:30, 26.03. 18:30, 02.04. 18:30', 'the three to come follow, and there are four');

-- ── an hour that is over ──────────────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('over', pg_temp.publish(pg_temp.entry(706, '{"starts_local": "18:00"}', 'cancel')));
select is(pg_temp.class(706), pg_temp.kept('class 6'), 'the class of tonight is not moved to six: it stays at nine, with its people');
select is(pg_temp.begun(pg_temp.kept('over')), '706 2031-03-12 21:00 hour_over', 'the answer names it, and why');
select is(pg_temp.hour(706, pg_temp.d(1)), 'scheduled 19.03. 18:00', 'next week it is at six');
insert into kept values ('new', pg_temp.publish(jsonb_build_object('kind', 'entry', 'entry', (pg_temp.entry(701, jsonb_build_object(
  'starts_local', '08:00', 'practitioner_id', pg_temp.u(520), 'room_id', pg_temp.u(420))) -> 'entry'))));
select is(pg_temp.begun(pg_temp.kept('new')), 'none 2031-03-12 08:00 hour_over', 'a new weekly class for eight in the morning: none today, and why');
select is((select string_agg(to_char(starts_at at time zone 'Europe/Paris', 'DD.MM. HH24:MI'), ', ' order by starts_at)
             from (select starts_at from public.sessions where practitioner_id = pg_temp.u(520) order by starts_at limit 2) s),
          '19.03. 08:00, 26.03. 08:00', 'its first date is next week');
select is((select public.session_generate(id, pg_temp.d(5)) -> 'begun' from public.session_timetable_entries where practitioner_id = pg_temp.u(520)),
          '[]', 'a later run says it no more');
select is(pg_temp.begun(pg_temp.publish((select jsonb_build_object('kind', 'entry', 'entry_id', id, 'expected_revision', revision, 'entry',
            pg_temp.entry(701, jsonb_build_object('starts_local', '08:15', 'practitioner_id', pg_temp.u(520), 'room_id', pg_temp.u(420))) -> 'entry')
            from public.session_timetable_entries where practitioner_id = pg_temp.u(520)))), 'nobody', 'nor does the next change of it');

-- ── one date of its own ───────────────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('plan 5', pg_temp.plan_of(705)), ('plan 7', pg_temp.plan_of(707));
select is(pg_temp.publish(pg_temp.dated(705, pg_temp.d(), '{"kind": "moved", "moved_to_date": "2031-03-12", "moved_to_time": "22:30"}', 'move')),
          'ERR DKO01 class_begun @item:1', 'this morning''s date is not moved any more');
select is(pg_temp.publish(pg_temp.dated(705, pg_temp.d(), jsonb_build_object('kind', 'moved', 'practitioner_id', pg_temp.u(521)))),
          'ERR DKO01 class_begun @item:1', 'nor given to another teacher');
select is(pg_temp.publish(pg_temp.dated(705, pg_temp.d(), '{"kind": "places", "capacity": 5}')), 'ERR DKO01 class_begun @item:1',
          'nor other places');
select is(pg_temp.publish(pg_temp.dated(705, pg_temp.d(), null)), 'ERR DKO01 class_begun @item:1', 'nor put back to the week');
select is(pg_temp.class(705) || ' ' || pg_temp.plan_of(705), pg_temp.kept('class 5') || ' ' || pg_temp.kept('plan 5'), 'nothing is written');
select is(pg_temp.publish(pg_temp.dated(707, pg_temp.d(), '{"kind": "moved", "moved_to_date": "2031-03-12", "moved_to_time": "19:59"}', 'move')),
          'ERR DKO01 hour_over @item:1', 'tonight''s date is not moved to an hour that is over');
select is(pg_temp.publish(pg_temp.dated(707, pg_temp.d(), '{"kind": "moved", "moved_to_date": "2031-03-11", "moved_to_time": "22:30"}', 'move')),
          'ERR DKO01 hour_over @item:1', 'nor to yesterday');
select is(pg_temp.class(707) || ' ' || pg_temp.plan_of(707), pg_temp.kept('class 7') || ' ' || pg_temp.kept('plan 7'), 'nothing is written');
select is(pg_temp.publish(pg_temp.dated(707, pg_temp.d(), '{"kind": "moved", "moved_to_date": "2031-03-12", "moved_to_time": "22:30"}', 'move'))::jsonb
            -> 'moved' -> 0 ->> 'session_id', pg_temp.id(707)::text, 'an hour still to come is taken, with the people booked');
select is(pg_temp.hour(707), 'scheduled 12.03. 22:30', 'and the class is then');
-- tonight's date has an hour of its own since; its weekly hour becomes one that is over
insert into kept values ('week over', pg_temp.publish(pg_temp.entry(707, '{"starts_local": "18:00"}', 'move')));
select is(pg_temp.publish(pg_temp.dated(707, pg_temp.d(), null, 'move')), 'ERR DKO01 hour_over @item:1',
          'a date does not go back to a weekly hour that is over');
-- calling a date off by hand
select is(pg_temp.publish(pg_temp.dated(713, pg_temp.d(), '{"kind": "cancelled"}', 'cancel'))::jsonb -> 'called_off' -> 0 ->> 'session_id',
          pg_temp.id(713)::text, 'a class of tonight is called off by hand');

-- ── what the teachers earn, and the job of the hour ───────────────────────────────────────────────────────────────────
select is(pg_temp.fees(), pg_temp.kept('fees'), 'the teachers earn for the day what they earned before all this');
insert into kept values ('written after', pg_temp.written());
do $job$ begin perform public.session_generate_ahead(); end $job$;
select is((select string_agg(coalesce(ahead_failure, '-'), '' order by id) from public.session_timetable_entries where workspace_id = pg_temp.u(101)
            and ahead_failure is not null), null, 'the job of the hour runs through');
select is((select string_agg(pg_temp.class(700 + n), ', ' order by n) from unnest(array[1, 2, 3, 4, 5, 8, 9, 10, 11, 12]) n),
          (select string_agg(pg_temp.kept('class ' || n), ', ' order by n) from unnest(array[1, 2, 3, 4, 5, 8, 9, 10, 11, 12]) n),
          'and leaves every class of the day that has begun as it was');
select is(public.session_prices_follow(pg_temp.u(101), pg_temp.u(301)), 0, 'no price is waiting to follow');
select is(pg_temp.class(701), pg_temp.kept('class 1'), 'the class of this morning is as it was at eight in the morning');

-- ── a class of the morning called off by hand ─────────────────────────────────────────────────────────────────────────
select is(pg_temp.publish(pg_temp.dated(705, pg_temp.d(), '{"kind": "cancelled"}', 'cancel'))::jsonb -> 'called_off' -> 0 ->> 'session_id',
          pg_temp.id(705)::text, 'whoever plans can say in the evening that the class of this morning was not given');
select is(pg_temp.class(705), 'cancelled exception 12.03. 08:30 T5 R5 12 1500 r1 cancelled/unpaid/given_back,cancelled/unpaid/given_back',
          'its two people get back what paid for it');
-- called off by hand with its people kept, and the weekly class changed after that
select is(pg_temp.publish(pg_temp.dated(703, pg_temp.d(), '{"kind": "cancelled"}', 'keep'))::jsonb -> 'called_off', '[]',
          'called off with the booked ones kept, a class with people stays');
insert into kept values ('after', pg_temp.publish(pg_temp.entry(703, '{"starts_local": "11:00"}', 'cancel')));
select is(pg_temp.class(703), pg_temp.kept('class 3'), 'a later change of the timetable does not call it off');
select is(pg_temp.begun(pg_temp.kept('after')), '703 2031-03-12 10:00 has_begun', 'and names it');
select is(pg_temp.hour(703, pg_temp.d(1)), 'scheduled 19.03. 11:00', 'the dates to come follow');
-- ── a course has its sessions, whatever the hour ──────────────────────────────────────────────────────────────────────
-- the dates to come of a course and those given, in their order
create function pg_temp.course(p_entry uuid) returns text language sql stable as $$
  select string_agg(to_char(starts_at at time zone 'Europe/Paris', 'DD.MM. HH24:MI'), ', ' order by starts_at)
    from public.sessions where entry_id = p_entry and state = 'scheduled'
$$;
insert into kept values ('course weekday', pg_temp.publish(pg_temp.entry(711, '{"weekday": 4}', 'cancel')));
select is(pg_temp.course(pg_temp.u(711)), '12.03. 11:30, 20.03. 11:30, 27.03. 11:30, 03.04. 11:30',
          'a course on Thursdays from now on: the session given this morning is its first, and it still has four');
select is(pg_temp.begun(pg_temp.kept('course weekday')), '711 2031-03-12 11:30 has_begun', 'the answer names the one given');
do $again$ begin perform public.session_generate(pg_temp.u(711), pg_temp.d(8)); end $again$;
select is(pg_temp.course(pg_temp.u(711)), '12.03. 11:30, 20.03. 11:30, 27.03. 11:30, 03.04. 11:30', 'a later run leaves it so');
insert into kept values ('new course', pg_temp.publish(jsonb_build_object('kind', 'entry', 'entry',
  (pg_temp.entry(708, jsonb_build_object('starts_local', '07:00', 'course_series_id', null, 'practitioner_id', pg_temp.u(519), 'room_id',
    pg_temp.u(419), 'course', '{"title": "Evening start", "occurrences": 4}'::jsonb)) -> 'entry'))));
select is(pg_temp.begun(pg_temp.kept('new course')), 'none 2031-03-12 07:00 hour_over', 'a new course for an hour that is over: none today, and why');
create function pg_temp.new_course() returns uuid language sql stable as $$
  select id from public.session_timetable_entries where practitioner_id = pg_temp.u(519)
$$;
select is((select valid_from::text from public.session_timetable_entries where id = pg_temp.new_course()) || ': ' || pg_temp.course(pg_temp.new_course()),
          '2031-03-19: 19.03. 07:00, 26.03. 07:00, 02.04. 07:00, 09.04. 07:00', 'it begins next week, with all its four sessions');
do $again$ begin perform public.session_generate(pg_temp.new_course(), pg_temp.d(8)); end $again$;
select is(pg_temp.course(pg_temp.new_course()), '19.03. 07:00, 26.03. 07:00, 02.04. 07:00, 09.04. 07:00', 'a later run leaves it so');

-- ── two changes of one class in one draft ─────────────────────────────────────────────────────────────────────────────
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local, duration_minutes,
  capacity, valid_from) values (pg_temp.u(715), pg_temp.u(101), pg_temp.u(301), pg_temp.u(518), pg_temp.u(418), 3, '22:00', 60, 12, pg_temp.d());
do $gen$ begin perform public.session_generate(pg_temp.u(715), pg_temp.d(5)); end $gen$;
insert into kept values ('twice', pg_temp.publish(jsonb_build_array(pg_temp.entry(715, '{"starts_local": "18:00"}'),
  pg_temp.dated(715, pg_temp.d(), '{"kind": "cancelled"}'))));
select is(pg_temp.hour(715) || ', ' || pg_temp.begun(pg_temp.kept('twice')), 'cancelled 12.03. 22:00, nobody',
          'a class the second change calls off is not named as staying');

-- ── the hour the clocks go forward, and a business on the other side of the earth ─────────────────────────────────────
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local, duration_minutes,
  capacity, valid_from, dst_policy) values
  (pg_temp.u(716), pg_temp.u(101), pg_temp.u(301), pg_temp.u(517), pg_temp.u(417), 7, '02:30', 60, 12, '2031-03-30', 'earlier');
do $clock$ begin
  perform set_config('deskilo.clock', pg_temp.u(101) || '=' || extract(epoch from timestamptz '2031-03-30 01:10Z') || '|', true);
  perform public.session_generate(pg_temp.u(716), '2031-04-10');
end $clock$;
select is((select to_char(starts_at at time zone 'UTC', 'DD.MM. HH24:MI') from public.sessions where entry_id = pg_temp.u(716) and recurrence_date = '2031-03-30'),
          '30.03. 01:30', 'at ten past three the class of half past two, an hour that night has not, is still to come');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(102), 'Studio far', 'FR', 'EUR', 'Pacific/Noumea', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(311), pg_temp.u(102), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(431), pg_temp.u(102), 'R', 'studio', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(531), pg_temp.u(102), 'T');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(102), pg_temp.u(531), pg_temp.u(311));
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local, duration_minutes,
  capacity, valid_from) values
  (pg_temp.u(721), pg_temp.u(102), pg_temp.u(311), pg_temp.u(531), pg_temp.u(431), 4, '07:30', 30, 12, '2031-03-13'),
  (pg_temp.u(722), pg_temp.u(102), pg_temp.u(311), pg_temp.u(531), pg_temp.u(431), 4, '08:30', 30, 12, '2031-03-13');
-- it is Thursday, five and then a quarter to eight in the morning there, and Wednesday still in Paris
do $far$ begin
  perform set_config('deskilo.clock', pg_temp.u(102) || '=' || extract(epoch from timestamptz '2031-03-12 18:00Z') || '|', true);
  perform public.session_generate(e, '2031-03-20') from unnest(array[pg_temp.u(721), pg_temp.u(722)]) e;
  perform set_config('deskilo.clock', pg_temp.u(102) || '=' || extract(epoch from timestamptz '2031-03-12 20:45Z') || '|', true);
  update public.session_timetable_entries set retired_at = public.business_now(workspace_id) where workspace_id = pg_temp.u(102);
end $far$;
select is(pg_temp.begun(public.session_generate(pg_temp.u(721), '2031-03-20', 'cancel')::text), '721 2031-03-13 21:30 has_begun',
          'there the class of half past seven has begun, on the day of the business');
select is((select state from public.sessions where entry_id = pg_temp.u(721) and recurrence_date = '2031-03-13'), 'scheduled', 'and stays');
select is(public.session_generate(pg_temp.u(722), '2031-03-20', 'cancel') ->> 'cancelled', '2', 'the class of half past eight is taken off');
select * from finish();
rollback;
