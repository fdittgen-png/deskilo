-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A weekly class changed from a date on, and the dates a publication could not make so. The dates before keep what
-- they have, also one that had a day of its own and one that was called off; the date it is changed on follows the class
-- again and keeps its own places; the people of the later dates move along on the same session and are told, those of the
-- earlier ones are not. A later change of the class leaves the kept dates. Refused: a `from` without its entry, a day the
-- class is not given on, another weekday, a course, an older revision; a publication refused changes nothing. A date whose
-- room somebody booked as a place then is named as not given. Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001339' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as person n; its error with detail and hint, or its value
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
-- the class's date [n] weeks from its first, a week from today
create function pg_temp.d(n int) returns date language sql stable as $$
  select public.workspace_today(pg_temp.u(101)) + 7 + 7 * n
$$;
create function pg_temp.session_on(n int) returns uuid language sql stable as $$
  select id from public.sessions where entry_id = pg_temp.u(701) and recurrence_date = pg_temp.d(n)
$$;
-- how the class stands on its date [n]: days later, hour, practitioner, room, state
create function pg_temp.stands(n int) returns text language sql stable as $$
  select concat_ws(' ', (s.starts_at at time zone 'Europe/Paris')::date - s.recurrence_date,
                   to_char(s.starts_at at time zone 'Europe/Paris', 'HH24:MI'), p.display_name, r.name, s.state)
    from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
    left join public.session_rooms r on r.id = s.room_id
   where s.id = pg_temp.session_on(n)
$$;
-- who leads the class on its date [n], in order, and how many places it has
create function pg_temp.led(n int) returns text language sql stable as $$
  select string_agg(p.display_name, '+' order by l.position) || ' ' || max(s.capacity)
    from public.sessions s join public.session_leaders l on l.session_id = s.id
    join public.session_practitioners p on p.id = l.practitioner_id
   where s.id = pg_temp.session_on(n)
$$;
-- the entry as a draft writes it, with [p_with] over it
create function pg_temp.entry(p_with jsonb) returns jsonb language sql stable as $$
  select jsonb_build_object('service_id', e.service_id, 'practitioner_id', e.practitioner_id, 'room_id', e.room_id,
           'weekday', e.weekday, 'starts_local', e.starts_local, 'duration_minutes', e.duration_minutes,
           'capacity', e.capacity, 'valid_from', e.valid_from, 'valid_until', e.valid_until, 'dst_policy', e.dst_policy) || p_with
    from public.session_timetable_entries e where e.id = pg_temp.u(701)
$$;
create function pg_temp.weekly(p_with jsonb, p_from date, p_booked text, p_revision int default null) returns jsonb
  language sql stable as $$
  select jsonb_strip_nulls(jsonb_build_object('kind', 'entry', 'entry_id', e.id, 'expected_revision',
           coalesce(p_revision, e.revision), 'from', p_from, 'booked', p_booked)) || jsonb_build_object('entry', pg_temp.entry(p_with))
    from public.session_timetable_entries e where e.id = pg_temp.u(701)
$$;
create function pg_temp.save(p_items jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.session_change_set_save(pg_temp.u(101), null, null, 'plan', %L::jsonb)::text$s$,
                                  p_items))
$$;
-- a draft saved and published by the owner under request p_req
create function pg_temp.publish(p_items jsonb, p_req int) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'plan', %L::jsonb) ->> 'set_id')::uuid, 1,
    pg_temp.u(%s))::text$s$, p_items, p_req))
$$;
create function pg_temp.told(p_member int) returns bigint language sql stable as $$
  select count(*) from public.session_notices where member_id = pg_temp.u(p_member) and kind = 'session_moved'
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'from1339-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio from', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionNotices": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 4) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
-- Studio 2 is an office of the plan, so it can be booked as a place
insert into public.levels (id, workspace_id, name) values (pg_temp.u(901), pg_temp.u(101), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(902), pg_temp.u(101), pg_temp.u(901), 'O', 0, 0, 10, 10);
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio1', 12, null, null),
  (pg_temp.u(402), pg_temp.u(101), 'Studio2', 12, 'office', pg_temp.u(902));
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben'), (pg_temp.u(503), pg_temp.u(101), 'Cleo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301));
-- Ana in Studio 1 at 10:00, every week from next week; seven dates within the eight weeks made ahead
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from)
select pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), extract(isodow from pg_temp.d(0))::int,
       '10:00', 60, 12, pg_temp.d(0);
-- Cleo organises it; date 1 is given a day later at 09:00, date 2 is called off, date 3 has a stand-in and two places more
insert into public.session_entry_leaders (workspace_id, entry_id, practitioner_id, role, position) values
  (pg_temp.u(101), pg_temp.u(701), pg_temp.u(503), 'organiser', 1);
insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date, moved_to_time,
                                                 practitioner_id, capacity) values
  (pg_temp.u(101), pg_temp.u(701), pg_temp.d(1), 'moved', pg_temp.d(1) + 1, '09:00', null, null),
  (pg_temp.u(101), pg_temp.u(701), pg_temp.d(2), 'cancelled', null, null, null, null),
  (pg_temp.u(101), pg_temp.u(701), pg_temp.d(3), 'restaffed', null, null, pg_temp.u(502), 14);
do $gen$ begin perform public.session_generate(pg_temp.u(701), public.session_horizon(pg_temp.u(101))); end $gen$;
-- 202 booked the first date, 203 the fourth, 204 the fifth
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.session_on(0), pg_temp.u(202), 'booked'),
  (pg_temp.u(603), pg_temp.u(101), pg_temp.session_on(3), pg_temp.u(203), 'booked'),
  (pg_temp.u(604), pg_temp.u(101), pg_temp.session_on(4), pg_temp.u(204), 'booked');
create temp table before as select n, pg_temp.session_on(n) as id, pg_temp.stands(n) as stands from generate_series(0, 5) n;

-- ── what is refused, and changes nothing ───────────────────────────────────────────────────────────────────────────
select is(pg_temp.save(jsonb_build_array(jsonb_build_object('kind', 'entry', 'from', pg_temp.d(3), 'entry', pg_temp.entry('{}')))),
          'ERR DKO01 item_malformed @item:1', 'a new class does not begin with a `from`');
select is(pg_temp.publish(jsonb_build_array(pg_temp.weekly('{"starts_local": "18:00"}', pg_temp.d(3) + 1, 'move')), 911),
          'ERR DKO01 not_a_recurrence @item:1', 'nor does a change begin on a day the class is not given');
select is(pg_temp.publish(jsonb_build_array(pg_temp.weekly(
            jsonb_build_object('weekday', extract(isodow from pg_temp.d(3) + 1)::int), pg_temp.d(3), 'move')), 912),
          'ERR DKO01 from_changes_more @item:1', 'another weekday would leave the dates before without their class');
select is(pg_temp.publish(jsonb_build_array(pg_temp.weekly('{"course": {"title": "Six evenings"}}', pg_temp.d(3), 'move')), 914),
          'ERR DKO01 from_changes_more @item:1', 'nor does a class become a course on the way');
select is(pg_temp.publish(jsonb_build_array(pg_temp.weekly('{"starts_local": "18:00"}', pg_temp.d(3), 'move', 7)), 913),
          'ERR DKO05 1 @item:1', 'a change planned on an older timetable is refused as such');
select is((select string_agg(pg_temp.stands(n), '|' order by n) from generate_series(0, 5) n),
          (select string_agg(stands, '|' order by n) from before), 'refused, it leaves every date');

-- ── every week from the fourth date: at 18:00, with Ben alone, in Studio 2 ─────────────────────────────────────────
create temp table published as
select pg_temp.publish(jsonb_build_array(pg_temp.weekly(jsonb_build_object('starts_local', '18:00',
         'practitioner_id', pg_temp.u(502), 'room_id', pg_temp.u(402),
         'leaders', jsonb_build_array(jsonb_build_object('practitioner_id', pg_temp.u(502), 'role', 'teacher'))),
         pg_temp.d(3), 'move')), 921)::jsonb r;
grant select on published to authenticated;
select is(pg_temp.stands(0), '0 10:00 Ana Studio1 scheduled', 'a date before stays at its hour, with its teacher, in its room');
select is(pg_temp.stands(1), '1 09:00 Ana Studio1 scheduled', 'one that had a day of its own keeps it');
select is(pg_temp.led(0) || '|' || pg_temp.led(1), 'Ana+Cleo 12|Ana+Cleo 12', 'both are still led by the two');
select is(pg_temp.stands(2), null, 'one that was called off stays off');
select is(pg_temp.stands(3), '0 18:00 Ben Studio2 scheduled', 'the date it is changed on follows');
select is(pg_temp.stands(5), '0 18:00 Ben Studio2 scheduled', 'and so do the later ones');
select is(pg_temp.led(5), 'Ben 12', 'which Ben leads alone');
select is(pg_temp.led(3), 'Ben 14', 'the date it is changed on keeps the places it had more');
select is((select string_agg(pg_temp.session_on(n)::text, '|' order by n) from generate_series(3, 5) n),
          (select string_agg(id::text, '|' order by n) from before where n >= 3), 'each is the class it was');
select is((select string_agg(k ->> 'session_id', '|' order by k ->> 'starts_at') from published, jsonb_array_elements(r -> 'moved') k),
          pg_temp.session_on(3) || '|' || pg_temp.session_on(4), 'the publication names the two that moved with their people');
select is((select (r -> 'kept')::text || (r -> 'called_off')::text || (r -> 'not_given')::text from published), '[][][]',
          'and nothing else');
select is(pg_temp.told(202) || '/' || pg_temp.told(203) || '/' || pg_temp.told(204), '0/1/1',
          'the people of the later dates are told once that it moved, the one of the first is not');

-- ── the class changed again, for good ──────────────────────────────────────────────────────────────────────────────
select is(pg_temp.publish(jsonb_build_array(pg_temp.weekly('{"starts_local": "19:00"}', null, 'move')), 931)::jsonb
            -> 'applied' -> 0 ->> 'position', '1', 'a change without a `from` is for every date to come');
select is(pg_temp.stands(0) || '|' || pg_temp.stands(1) || '|' || pg_temp.stands(4),
          '0 10:00 Ana Studio1 scheduled|1 09:00 Ana Studio1 scheduled|0 19:00 Ben Studio2 scheduled',
          'yet a date that keeps its own keeps it');

-- ── a date whose room is booked as a place then ────────────────────────────────────────────────────────────────────
insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at)
select pg_temp.u(101), pg_temp.u(202), pg_temp.u(902), (pg_temp.d(5) + time '20:00') at time zone 'Europe/Paris',
       (pg_temp.d(5) + time '21:00') at time zone 'Europe/Paris';
create temp table skipped as
select pg_temp.publish(jsonb_build_array(pg_temp.weekly('{"starts_local": "20:00"}', pg_temp.d(4), 'move'),
                                         pg_temp.weekly('{"starts_local": "20:15"}', pg_temp.d(4), 'move')), 941)::jsonb r;
grant select on skipped to authenticated;
select is((select r -> 'not_given' from skipped),
          jsonb_build_array(jsonb_build_object('service_id', pg_temp.u(301), 'day', pg_temp.d(5), 'reason', 'room_place_booked')),
          'the date is named, once, though two changes met the booking');
select is(pg_temp.stands(4) || '|' || pg_temp.stands(5),
          '0 20:15 Ben Studio2 scheduled|0 19:00 Ben Studio2 scheduled', 'it stays as it was, the others follow');
select is(pg_temp.stands(3), '0 19:00 Ben Studio2 scheduled', 'the dates before keep their hour');
select is(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101),
            (select id from public.session_change_sets where published_request_id = pg_temp.u(941)), 1, pg_temp.u(941))::text$s$)::jsonb,
          (select r from skipped) || '{"replayed": true}', 'asked again, the answer is the same');
select is(pg_temp.run_as(1, format($s$select public.session_entry_hold(pg_temp.u(101), pg_temp.u(701), 1, %L::date, '{}')$s$,
                                   pg_temp.d(3))), 'ERR 42501', 'nobody holds dates but through a publication');

select * from finish();
rollback;
