-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3631 (1074, studio S2): the timetable. A wall time the clock skips or repeats resolves by the entry's policy, in Paris and in
-- New York. An entry makes one session per weekday from its first day to its last, none on a closure day, a Saturday too
-- (the place's open weekdays do not apply), as many as its course holds; a second run makes nothing new; a moved exception
-- keeps the session's id and its booking through a rerun; a cancelled one and a new closure day cancel what nobody booked
-- and keep what somebody booked as affected; a practitioner or a room already taken -- buffers included -- refuses the run
-- naming the day. The hourly run makes every business's sessions ahead: one business's failing entry is recorded and the
-- others are made. The commands are whoever manages the services', while the sessions are on, from the revision read; moving
-- or cancelling booked sessions works whether or not notices are on; nobody writes the entries directly. Rolled back.
begin;
select plan(44);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003631' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- a statement as the server; its error with detail and hint, or its value
create function pg_temp.srv(p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  execute p_sql into v;
  return coalesce(v, 'null');
exception when others then
  get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || coalesce(' @' || nullif(h, ''), '');
end $f$;
create function pg_temp.wall(p_day date, p_time time, p_zone text, p_policy text) returns text language sql as $$
  select to_char(w.instant at time zone 'UTC', 'YYYY-MM-DD HH24:MI') || 'Z ' || coalesce(w.note, '-')
    from public.session_wall_instant(p_day, p_time, p_zone, p_policy) w;
$$;
create function pg_temp.made(p_entry int) returns text language sql as $$
  select string_agg(to_char(s.starts_at at time zone 'Europe/Paris', 'MM-DD HH24:MI') || ' ' || s.state, ', '
                    order by s.recurrence_date)
    from public.sessions s where s.entry_id = pg_temp.u(p_entry);
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3631-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(103), 'Studio off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, 60, 'appointment', 1, 'on_site'),
  (pg_temp.u(303), pg_temp.u(101), 'Pilates course', 9000, 60, 'course', 10, 'on_site'),
  (pg_temp.u(304), pg_temp.u(103), 'Yoga off', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12),
  (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'),
  (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), p, s from unnest(array[pg_temp.u(501), pg_temp.u(502)]) p,
                                  unnest(array[pg_temp.u(301), pg_temp.u(302), pg_temp.u(303)]) s;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(303), 'Pilates in January', 3);
insert into public.closure_days (workspace_id, day, reason) values (pg_temp.u(101), '2030-01-15', 'holiday');
-- Tuesdays at 10:00 in January and February 2030, Ana in Studio 1, fifteen minutes to clear the room after
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, buffer_after_minutes, capacity, valid_from, valid_until) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), 2, '10:00', 60, 15, 12, '2030-01-01', '2030-02-28');

-- ── a wall time in a zone ──
select is(pg_temp.wall('2030-06-03', '10:00', 'Europe/Paris', 'earlier'), '2030-06-03 08:00Z -', 'an ordinary day has one instant');
select is(pg_temp.wall('2030-03-31', '02:30', 'Europe/Paris', 'earlier'), '2030-03-31 01:30Z gap',
          'Paris skips 02:30 in spring: earlier takes the winter offset (03:30 on the clock)');
select is(pg_temp.wall('2030-03-31', '02:30', 'Europe/Paris', 'later'), '2030-03-31 00:30Z gap',
          'later takes the summer offset (01:30 on the clock)');
select is(pg_temp.wall('2030-10-27', '02:30', 'Europe/Paris', 'earlier'), '2030-10-27 00:30Z fold',
          'Paris repeats 02:30 in autumn: earlier is the first one');
select is(pg_temp.wall('2030-10-27', '02:30', 'Europe/Paris', 'later'), '2030-10-27 01:30Z fold', 'later the second one');
select is(pg_temp.wall('2030-03-10', '02:30', 'America/New_York', 'earlier'), '2030-03-10 07:30Z gap',
          'New York skips 02:30 in spring: earlier takes the winter offset');
select is(pg_temp.wall('2030-03-10', '02:30', 'America/New_York', 'later'), '2030-03-10 06:30Z gap', 'later the summer one');
select is(pg_temp.wall('2030-11-03', '01:30', 'America/New_York', 'earlier'), '2030-11-03 05:30Z fold',
          'New York repeats 01:30 in autumn: earlier is the first one');
select is(pg_temp.wall('2030-11-03', '01:30', 'America/New_York', 'later'), '2030-11-03 06:30Z fold', 'later the second one');

-- ── making an entry's sessions ──
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(701), '2030-02-28') ->> 'made'$s$), '8',
          'nine Tuesdays, one of them a closure day: eight sessions');
select is((select count(*)::int from public.sessions s where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-01-15'), 0,
          'none on the closure day');
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(701), '2030-02-28')::text$s$),
          '{"made": 0, "begun": [], "moved": [], "changed": 0, "skipped": [], "affected": [], "cancelled": 0, "called_off": []}', 'a second run makes nothing new');
select is((select count(*)::int from public.sessions s where s.entry_id = pg_temp.u(701)), 8, 'still eight');
select is((select s.occupied from public.sessions s where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-01-08'),
          tstzrange('2030-01-08 09:00Z', '2030-01-08 10:15Z', '[)'), 'its occupied range holds the buffer after it');

-- a Saturday class, though the place may be booked Monday to Friday only
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until) values
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(402), 6, '09:00', 60, 12, '2030-01-05', '2030-01-05');
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(702), '2030-02-28') ->> 'made'$s$), '1',
          'a Saturday entry makes its session');

-- a course makes as many sessions as its series holds
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
  starts_local, duration_minutes, capacity, valid_from) values
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(303), pg_temp.u(502), pg_temp.u(402), pg_temp.u(601), 4, '18:00', 60, 10, '2030-01-01');
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(703), '2030-03-31') ->> 'made'$s$), '3',
          'a course of three makes three sessions');

-- ── exceptions and later changes ──
insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date, moved_to_time)
values (pg_temp.u(101), pg_temp.u(701), '2030-01-22', 'moved', '2030-01-23', '10:00');
create temp table moved as
  select s.id from public.sessions s where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-01-22';
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(701), '2030-02-28') ->> 'changed'$s$), '1',
          'a moved exception changes one session');
select is((select s.id from public.sessions s where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-01-22'),
          (select id from moved), 'the moved session keeps its id');
select is((select to_char(s.starts_at at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') from public.sessions s
            where s.id = (select id from moved)), '2030-01-23 10:00', 'and is on Wednesday');
insert into public.session_bookings (workspace_id, session_id, member_id, state)
values (pg_temp.u(101), (select id from moved), pg_temp.u(202), 'booked');
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(701), '2030-02-28')::text$s$),
          '{"made": 0, "begun": [], "moved": [], "changed": 0, "skipped": [], "affected": [], "cancelled": 0, "called_off": []}', 'a rerun leaves the moved, booked session alone');
select is((select count(*)::int from public.session_bookings b where b.session_id = (select id from moved)), 1,
          'its booking is still there');

insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind)
values (pg_temp.u(101), pg_temp.u(701), '2030-01-29', 'cancelled');
insert into public.closure_days (workspace_id, day, reason) values (pg_temp.u(101), '2030-02-05', 'closed'),
                                                                   (pg_temp.u(101), '2030-02-12', 'closed');
insert into public.session_bookings (workspace_id, session_id, member_id, state)
select pg_temp.u(101), s.id, pg_temp.u(202), 'booked' from public.sessions s
 where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-02-12';
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(701), '2030-02-28') ->> 'cancelled'$s$), '2',
          'a cancelled date and a new closure day cancel the two sessions nobody booked');
select is((select s.state || ' ' || s.state_reason from public.sessions s
            where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-01-29'), 'cancelled exception',
          'the cancelled date says why');
select is((select s.state || ' ' || s.state_reason from public.sessions s
            where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-02-05'), 'cancelled closed', 'so does the closure');
select is((select s.state from public.sessions s where s.entry_id = pg_temp.u(701) and s.recurrence_date = '2030-02-12'),
          'scheduled', 'a booked session on a new closure day stays, to be decided');
select is(pg_temp.srv($s$select jsonb_array_length(public.session_generate(pg_temp.u(701), '2030-02-28') -> 'affected')::text$s$),
          '1', 'and is returned as affected');

-- ── clashes ──
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until) values
  (pg_temp.u(704), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(402), 2, '10:30', 60, 12, '2030-01-01', '2030-01-31'),
  (pg_temp.u(705), pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(401), 2, '11:10', 60, 12, '2030-01-01', '2030-01-31');
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(704), '2030-02-28')::text$s$),
          'ERR DKO02 practitioner_taken @2030-01-01', 'the practitioner already taken refuses the run, naming the day');
select is(pg_temp.srv($s$select public.session_generate(pg_temp.u(705), '2030-02-28')::text$s$),
          'ERR DKO02 room_taken @2030-01-01', 'the room still being cleared after a session refuses it too');
select is((select count(*)::int from public.sessions s where s.entry_id in (pg_temp.u(704), pg_temp.u(705))), 0,
          'and makes none of them');

-- ── the hourly run: one business's failing entry is recorded and the others are made ──
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(104), 'Studio broken', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(205), pg_temp.u(104), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(305), pg_temp.u(104), 'Yoga broken', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(403), pg_temp.u(104), 'Room B', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(503), pg_temp.u(104), 'Cleo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
values (pg_temp.u(104), pg_temp.u(503), pg_temp.u(305));
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from) values
  (pg_temp.u(706), pg_temp.u(104), pg_temp.u(305), pg_temp.u(503), pg_temp.u(403),
   extract(isodow from public.workspace_today(pg_temp.u(104)) + 1)::int, '06:00', 60, 12, public.workspace_today(pg_temp.u(104))),
  (pg_temp.u(707), pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(402),
   extract(isodow from public.workspace_today(pg_temp.u(101)) + 1)::int, '06:00', 60, 12, public.workspace_today(pg_temp.u(101)));
-- the broken business's sessions fail with an error no rule of the timetable names (a test-only trigger, rolled back)
create function public.zz_timetable_probe_breaks() returns trigger language plpgsql as $f$
begin
  if new.workspace_id = pg_temp.u(104) then
    raise exception 'probe' using errcode = '22012';
  end if;
  return new;
end $f$;
create trigger zz_timetable_probe_breaks before insert on public.sessions
  for each row execute function public.zz_timetable_probe_breaks();
select public.session_generate_ahead();
select ok((select count(*) from public.sessions s where s.entry_id = pg_temp.u(707)) > 0,
          'the hourly run makes the sessions of a business whose entry works');
select is((select count(*)::int from public.sessions s where s.entry_id = pg_temp.u(706)), 0,
          'and none of the failing one');
select is((select left(t.ahead_failure, 5) from public.session_timetable_entries t where t.id = pg_temp.u(706)), '22012',
          'whose failure is recorded on its entry');
drop trigger zz_timetable_probe_breaks on public.sessions;

-- ── the commands ──
select is(pg_temp.run_as(1, format($s$select public.session_entry_save(%L, null, null, %L::jsonb) ->> 'revision'$s$,
          pg_temp.u(101), jsonb_build_object('service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(502),
            'room_id', pg_temp.u(402), 'weekday', extract(isodow from public.workspace_today(pg_temp.u(101)) + 1)::int, 'starts_local', '07:00',
            'valid_from', public.workspace_today(pg_temp.u(101)) + 1,
            'valid_until', public.workspace_today(pg_temp.u(101)) + 21))), '1',
          'whoever manages the services saves an entry');
select is((select count(*)::int from public.sessions s join public.session_timetable_entries t on t.id = s.entry_id
            where t.starts_local = '07:00' and s.workspace_id = pg_temp.u(101)), 3,
          'and its sessions of the coming weeks are made with it');
select is(pg_temp.run_as(1, format($s$select public.session_entry_save(%L, %L, 0, %L::jsonb)::text$s$,
          pg_temp.u(101), pg_temp.u(702), jsonb_build_object('service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(502),
            'room_id', pg_temp.u(402), 'weekday', 6, 'starts_local', '09:00', 'valid_from', '2030-01-05'))), 'ERR DKO05 1',
          'a change from an old revision is refused, naming the current one');
select is(pg_temp.run_as(1, format($s$select public.session_entry_save(%L, %L, 1, %L::jsonb, 'cancel') ->> 'revision'$s$,
          pg_temp.u(101), pg_temp.u(702), jsonb_build_object('service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(502),
            'room_id', pg_temp.u(402), 'weekday', 6, 'starts_local', '09:00', 'valid_from', '2030-01-05',
            'valid_until', '2030-01-05'))), '2',
          'cancelling a booked session works with notices off (decision 13 Dec 2026)');
select is((select count(*)::int from public.session_notices n join public.session_bookings b on b.id = n.booking_id
            join public.sessions s on s.id = b.session_id where s.entry_id = pg_temp.u(702)), 0,
          'and with notices off nobody is told');
select is(pg_temp.run_as(1, format($s$select public.session_entry_save(%L, null, null, %L::jsonb)::text$s$,
          pg_temp.u(101), jsonb_build_object('service_id', pg_temp.u(302), 'practitioner_id', pg_temp.u(502), 'weekday', 1,
            'starts_local', '09:00', 'valid_from', '2030-01-05'))), 'ERR DKO01 appointment_not_timetabled',
          'an appointment is not timetabled');
select is(pg_temp.run_as(2, format($s$select public.session_entry_save(%L, null, null, '{}'::jsonb)::text$s$, pg_temp.u(101))),
          'ERR DKN01 not_allowed', 'a plain member does not write the timetable');
select is(pg_temp.run_as(1, format($s$select public.session_entry_save(%L, null, null, '{}'::jsonb)::text$s$, pg_temp.u(103))),
          'ERR DKN01', 'nor anyone while the sessions are off');
-- on 701, which still runs (702 was cancelled above): its current revision is read, so only the date can be refused
select is(pg_temp.run_as(1, format($s$select public.session_exception_save(%L, %L, %s, '2030-01-07', '{"kind": "cancelled"}')::text$s$,
          pg_temp.u(101), pg_temp.u(701),
          (select t.revision from public.session_timetable_entries t where t.id = pg_temp.u(701)))),
          'ERR DKO01 not_a_recurrence', 'an exception falls on a day of the entry');
select is(pg_temp.run_as(1, format($s$insert into public.session_timetable_entries (workspace_id, service_id, practitioner_id,
          weekday, starts_local, duration_minutes, capacity, valid_from) values (%L, %L, %L, 1, '09:00', 60, 5, '2030-01-01')
          returning 'ok'$s$, pg_temp.u(101), pg_temp.u(301), pg_temp.u(502))), 'ERR 42501', 'nobody writes an entry directly');
select is(pg_temp.run_as(1, format($s$insert into public.session_settings (workspace_id, generate_weeks_ahead) values (%L, 4)
          returning generate_weeks_ahead::text$s$, pg_temp.u(101))), '4',
          'whoever manages the services sets how many weeks ahead');
select is(pg_temp.run_as(2, format($s$update public.session_settings set generate_weeks_ahead = 2 where workspace_id = %L
          returning 'x'$s$, pg_temp.u(101))), 'null', 'a plain member changes nothing');

select * from finish();
rollback;
