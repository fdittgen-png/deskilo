-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A class whose usual places or kind of room changed: its planned times follow in one publication of the planner, with the
-- changes in the shape the app writes them. A time that fits takes the new places and keeps who booked it; a time with more
-- bookings than the new places is written down as it stands first and stays; other places alone tell nobody, another room
-- takes the people booked along and tells each once. A room too small for the class refuses the whole publication. A draft
-- emptied and then published is accepted, changes no time and tells nobody: so the app takes a refused one back. Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001556' || lpad(n::text, 4, '0'))::uuid;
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
-- the first planned date: a week from today; the class is given on it and the three weeks after
create function pg_temp.d(n int default 0) returns date language sql stable as $$
  select public.workspace_today(pg_temp.u(101)) + 7 + 7 * n
$$;
-- the entry n as the app writes it whole, with p_over in its place
create function pg_temp.entry(n int, p_over jsonb, p_booked text default null) returns jsonb language sql stable as $$
  select jsonb_build_object('kind', 'entry', 'entry_id', e.id, 'expected_revision', e.revision, 'entry', jsonb_build_object(
           'service_id', e.service_id, 'practitioner_id', e.practitioner_id, 'room_id', e.room_id, 'course_series_id', null,
           'weekday', e.weekday, 'starts_local', to_char(e.starts_local, 'HH24:MI'), 'duration_minutes', e.duration_minutes,
           'buffer_before_minutes', 0, 'buffer_after_minutes', 0, 'capacity', e.capacity, 'valid_from', e.valid_from,
           'valid_until', e.valid_until, 'dst_policy', 'earlier', 'retired', false, 'copied_from_entry_id', null,
           'copied_from_date', null) || p_over)
         || case when p_booked is null then '{}' else jsonb_build_object('booked', p_booked) end
    from public.session_timetable_entries e where e.id = pg_temp.u(n)
$$;
-- one date of the entry n as the app writes it
create function pg_temp.dated(n int, p_day date, p_change jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('kind', 'exception', 'entry_id', e.id, 'expected_revision', e.revision, 'recurrence_date', p_day,
                            'change', p_change)
    from public.session_timetable_entries e where e.id = pg_temp.u(n)
$$;
create function pg_temp.publish(p_items jsonb, p_req int) returns text language sql as $$
  select pg_temp.run(format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'plan', %L::jsonb) ->> 'set_id')::uuid, 1,
    pg_temp.u(%s))::text$s$, p_items, p_req))
$$;
-- the places and the room of each date of the entry n
create function pg_temp.stand(n int) returns text language sql stable as $$
  select string_agg(s.capacity || ' ' || r.name, ', ' order by s.recurrence_date)
    from public.sessions s join public.session_rooms r on r.id = s.room_id
   where s.entry_id = pg_temp.u(n) and s.state = 'scheduled'
$$;
create function pg_temp.told() returns int language sql stable as $$
  select count(*)::int from public.session_notices where workspace_id = pg_temp.u(101) and kind = 'session_moved'
$$;
create function pg_temp.booked(n int) returns text language sql stable as $$
  select string_agg(c::text, ' ' order by day) from (
    select s.recurrence_date as day, count(b.id) filter (where b.state = 'booked') as c
      from public.sessions s left join public.session_bookings b on b.session_id = s.id
     where s.entry_id = pg_temp.u(n) group by 1) x
$$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$ begin delete from public.push_config; end $setup$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'follow1556-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio follow', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionNotices": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 6) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio', 'studio', 12),
  (pg_temp.u(402), pg_temp.u(101), 'Hall', 'hall', 30),
  (pg_temp.u(403), pg_temp.u(101), 'Cabin', 'cabin', 3);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- three classes of the day in the studio, at 10:00, 12:00 and 14:00, each on four dates
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), extract(isodow from pg_temp.d())::int,
       make_time(8 + 2 * n, 0, 0), 60, 12, pg_temp.d(), pg_temp.d(3) from generate_series(1, 3) n;
do $gen$ begin
  perform public.session_generate(pg_temp.u(700 + n), public.session_horizon(pg_temp.u(101))) from generate_series(1, 3) n;
end $gen$;
-- in each, two people booked the first date and five the second
insert into public.session_bookings (id, workspace_id, session_id, member_id, state)
select gen_random_uuid(), pg_temp.u(101), s.id, pg_temp.u(m), 'booked'
  from public.sessions s cross join generate_series(202, 206) m
 where s.workspace_id = pg_temp.u(101) and s.recurrence_date in (pg_temp.d(), pg_temp.d(1))
   and (s.recurrence_date = pg_temp.d(1) or m <= 203);
select is(pg_temp.booked(701), '2 5 0 0', 'two people booked the first date, five the second');

-- ── a draft emptied and then published ─────────────────────────────────────────────────────────────────────────────
create temp table emptied as
select (pg_temp.run(format($s$select public.session_change_set_save(pg_temp.u(101), null, null, 'plan', %L::jsonb)::text$s$,
          jsonb_build_array(pg_temp.entry(701, '{"capacity": 4}')))))::jsonb ->> 'set_id' as id;
grant select on emptied to authenticated;
select is(pg_temp.run($s$select public.session_change_set_save(pg_temp.u(101), (select id::uuid from emptied), 1, 'plan', '[]')
            ->> 'revision'$s$), '2', 'a draft is emptied');
select is(pg_temp.run($s$select public.session_change_set_publish(pg_temp.u(101), (select id::uuid from emptied), 2,
            pg_temp.u(900)) -> 'applied'$s$), '[]', 'and published: accepted, nothing is applied');
select is(pg_temp.stand(701), '12 Studio, 12 Studio, 12 Studio, 12 Studio', 'no time is changed');
select is(pg_temp.told(), 0, 'nobody is told');
select is((select state from public.session_change_sets where id = (select id::uuid from emptied)), 'published',
          'no draft is left open');

-- ── fewer places: the date with five people stays, the others follow ───────────────────────────────────────────────
select unalike(pg_temp.publish(jsonb_build_array(
            pg_temp.dated(701, pg_temp.d(1), '{"kind": "places", "leaders": null, "capacity": 12}'),
            pg_temp.dated(701, pg_temp.d(), '{"kind": "places", "leaders": null, "capacity": 4}'),
            pg_temp.entry(701, '{"capacity": 4}')), 901), 'ERR%', 'fewer places are published');
select is(pg_temp.stand(701), '4 Studio, 12 Studio, 4 Studio, 4 Studio', 'each date but the one with more bookings has them');
select is(pg_temp.booked(701), '2 5 0 0', 'everybody keeps their place');
select is(pg_temp.told(), 0, 'and nobody is told');

-- ── another room: all dates and the people booked move along ───────────────────────────────────────────────────────
select unalike(pg_temp.publish(jsonb_build_array(
            pg_temp.entry(702, jsonb_build_object('room_id', pg_temp.u(402)), 'move')), 902), 'ERR%', 'another room is published');
select is(pg_temp.stand(702), '12 Hall, 12 Hall, 12 Hall, 12 Hall', 'each date is given there');
select is(pg_temp.booked(702) || '/' || pg_temp.told(), '2 5 0 0/7', 'the seven booked keep their place and are told once each');

-- ── both: the date with five people keeps its places and its room ──────────────────────────────────────────────────
select unalike(pg_temp.publish(jsonb_build_array(
            pg_temp.dated(703, pg_temp.d(1), jsonb_build_object('kind', 'restaffed', 'practitioner_id', null, 'room_id', pg_temp.u(401),
                                                                'leaders', null, 'capacity', 12)),
            pg_temp.entry(703, jsonb_build_object('room_id', pg_temp.u(402), 'capacity', 4), 'move')), 903), 'ERR%',
          'places and room are published together');
select is(pg_temp.stand(703), '4 Hall, 12 Studio, 4 Hall, 4 Hall', 'the date with more bookings keeps both, the others follow');
select is(pg_temp.told(), 9, 'only the two who moved are told');

-- ── a room too small for the new places ────────────────────────────────────────────────────────────────────────────
select alike(pg_temp.publish(jsonb_build_array(
            pg_temp.dated(701, pg_temp.d(1), jsonb_build_object('kind', 'restaffed', 'practitioner_id', null, 'room_id', pg_temp.u(401),
                                                                'leaders', null, 'capacity', 12)),
            pg_temp.entry(701, jsonb_build_object('room_id', pg_temp.u(403), 'capacity', 8), 'move')), 904),
          'ERR DKO%@item:2%', 'a room too small for the places refuses the publication');
select is(pg_temp.stand(701) || '/' || pg_temp.told(), '4 Studio, 12 Studio, 4 Studio, 4 Studio/9', 'as a whole: nothing changed, nobody told');

select * from finish();
rollback;
