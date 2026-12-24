-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A teacher reads the operational record of a customer they teach: they led the appointment when it was booked, or were put
-- there by somebody else. session_teacher_placements holds who put the teacher of an appointment there, and when; the
-- server's functions alone read it. An appointment has one leader (978: appointment_one_leader), so there is no co-teacher here.
-- Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00546620' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the appointments: three days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
create function pg_temp.at(p_hour int) returns timestamptz language sql stable as $$
  select (pg_temp.d() + make_time(p_hour, 0, 0)) at time zone 'Europe/Paris'
$$;
-- [p_sql] as person n (nobody signed in for null): its value, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when n is null then '{"role": "anon"}'
    else jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text end, true);
  execute case when n is null then 'set local role anon' else 'set local role authenticated' end;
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
-- by which way person n reads the operational record of customer c (null: they do not)
create function pg_temp.way(n int, c int) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  v := public.client_record_access(pg_temp.u(101), pg_temp.u(200 + c));
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- person [p_by] books customer c with a practitioner at an hour of the day; the state of the booking. Request and hour are
-- the customer's own, so that every appointment is found by its customer.
create function pg_temp.book(c int, p_practitioner int, p_hour int, p_by int default null) returns text language sql as $f$
  select x::jsonb ->> 'state' from (select pg_temp.run_as(coalesce(p_by, c), format(
    'select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(900 + c), pg_temp.u(301),
    pg_temp.u(p_practitioner), pg_temp.at(p_hour), pg_temp.u(200 + c))) x) y
$f$;
-- the appointment customer c has now
create function pg_temp.session_of(c int) returns uuid language sql stable as $f$
  select b.session_id from public.session_bookings b where b.member_id = pg_temp.u(200 + c) and b.state <> 'cancelled'
$f$;
-- person n hands the appointment of customer c to a practitioner: who gives it then, or the refusal
create function pg_temp.hand(n int, p_req int, c int, p_practitioner uuid) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(n, format('select public.appointment_reassign_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                                pg_temp.session_of(c), p_practitioner));
  if v like 'ERR%' then return v; end if;
  return (select p.display_name from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
           where s.id = pg_temp.session_of(c));
end $f$;
-- An hour passes: all that was booked and placed so far is an hour older. One transaction has one time, and what is asked
-- here is what came first.
create function pg_temp.an_hour_passes() returns void language plpgsql as $f$
begin
  alter table public.session_bookings disable trigger user;
  update public.session_bookings set created_datetime = created_datetime - interval '1 hour' where workspace_id = pg_temp.u(101);
  alter table public.session_bookings enable trigger user;
  if to_regclass('public.session_teacher_placements') is not null then
    execute format('update public.session_teacher_placements set placed_at = placed_at - interval ''1 hour'' where workspace_id = %L', pg_temp.u(101));
  end if;
end $f$;
-- who stands as the teacher of customer c's appointment, and who put them there
create function pg_temp.placed(c int) returns text language plpgsql as $f$
declare v text;
begin
  execute format('select string_agg(p.display_name || '' by '' || coalesce(right(t.placed_by::text, 2)::int::text, ''the system''), '', '')
    from public.session_teacher_placements t join public.session_practitioners p on p.id = t.practitioner_id
   where t.session_id = %L', pg_temp.session_of(c)) into v;
  return coalesce(v, 'nobody');
exception when undefined_table then
  return 'no table';
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- 1 the owner; 2 Rita and 9 Nils, managers who may read records and administer none; 3 Sam, a manager at the desk;
-- 8 Ana, a teacher; 4 Clara, 5 Bea, 6 Dan, 7 Eva, 10 Fay, 11 Gil, 12 Hal, customers
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'reads5466-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 12) n;
insert into public.profiles (id, display_name) values (pg_temp.u(9), 'Nils')
on conflict (id) do update set display_name = excluded.display_name;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Practice Teachers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true, "clientRecords": true}',
   '{"member": ["makeReservations", "readClientRecords"], "admin": ["manageServices", "readClientRecords"]}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (2, 3, 9), 'active', '2026-01-01' from generate_series(1, 12) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery,
                             session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Consultation', 0, 60, 'appointment', 1, 'online', 60);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(208)), (pg_temp.u(502), pg_temp.u(101), 'Rita', pg_temp.u(202));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, '08:00', '20:00', true from unnest(array[501, 502]) p;

select is(concat_ws(' ', pg_temp.book(4, 502, 9), pg_temp.book(5, 501, 10), pg_temp.book(6, 501, 11), pg_temp.book(7, 501, 12),
                    pg_temp.book(10, 501, 13), pg_temp.book(11, 502, 14), pg_temp.book(12, 502, 15, 2)),
          'booked booked booked booked booked booked booked', 'six customers book themselves, and Rita books Hal');
do $$ begin perform pg_temp.an_hour_passes(); end $$;

-- ── led when booked ──
select is(pg_temp.way(2, 4), 'appointment_upcoming', 'Rita led Clara''s appointment when it was booked: she reads');
select is(pg_temp.placed(4), 'Rita by 4', 'the booking put her there');
select is(pg_temp.way(8, 4), null, 'Ana does not teach Clara and does not read');
select is(pg_temp.way(2, 12), null, 'the booking counts as before: one Rita made herself opens nothing');
-- the customer of an appointment comes and checks in with their own account
create function pg_temp.attends(c int) returns void language plpgsql as $f$
begin
  alter table public.session_bookings disable trigger user;
  update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_by = pg_temp.u(200 + c), checked_in_via = 'me'
   where member_id = pg_temp.u(200 + c) and state = 'booked';
  alter table public.session_bookings enable trigger user;
end $f$;
do $$ begin perform pg_temp.attends(12); end $$;
select is(pg_temp.way(2, 12), 'appointment_upcoming', 'Hal attended with his own check-in: she led it when it was booked and reads');

-- ── put there by a colleague ──
select is(pg_temp.way(8, 5), 'appointment_upcoming', 'Ana reads the record of Bea, who booked her');
select is(pg_temp.hand(3, 921, 5, pg_temp.u(502)), 'Rita', 'Sam enters Rita as the substitute');
select is(pg_temp.way(2, 5), 'appointment_upcoming', 'Rita was put there by somebody else: she reads');
select is(pg_temp.way(8, 5), null, 'Ana gives it no longer and reads no longer');
select is(pg_temp.placed(5), 'Rita by 3', 'one teacher stands there, put there by Sam');

-- ── put there by oneself ──
select is(pg_temp.hand(2, 922, 6, pg_temp.u(502)), 'Rita', 'Rita takes over Dan''s appointment');
select is(pg_temp.way(2, 6), null, 'she was not there when it was booked and nobody else put her there: she does not read');
select is(pg_temp.placed(6), 'Rita by 2', 'she put herself there');
select is((select string_agg(p.display_name || ' ' || l.role, ', ') from public.session_leaders l
             join public.session_practitioners p on p.id = l.practitioner_id where l.session_id = pg_temp.session_of(6)),
          'Rita teacher', 'and she teaches it');
select is(pg_temp.way(8, 6), null, 'Ana, who gave it before, does not read');
do $$ begin perform pg_temp.an_hour_passes(); end $$;
select is(pg_temp.way(2, 6), null, 'time changes nothing in it');
select is(pg_temp.hand(3, 923, 6, pg_temp.u(502)), 'Rita', 'Sam names her for the appointment she has already');
select is(pg_temp.placed(6), 'Rita by 2', 'which is no new placing');
select is(pg_temp.hand(3, 924, 6, pg_temp.u(501)) || ' ' || pg_temp.hand(3, 925, 6, pg_temp.u(502)), 'Ana Rita',
          'Sam gives it back to Ana, then to Rita');
select is(pg_temp.way(2, 6), 'appointment_upcoming', 'coming back is a new placing, by Sam this time: she reads');
select is(pg_temp.hand(2, 926, 6, pg_temp.u(501)) || ' ' || pg_temp.hand(2, 927, 6, pg_temp.u(502)), 'Ana Rita',
          'Rita gives it to Ana and takes it back');
select is(pg_temp.way(2, 6), null, 'and that is her own placing');
do $$ begin perform pg_temp.attends(6); end $$;
select is(pg_temp.way(2, 6), null, 'Dan''s own check-in changes nothing in it');

-- ── what is no placing ──
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(502), 'owner', '2026-01-01');
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
  update public.sessions set engagement_id = pg_temp.u(601) where id = pg_temp.session_of(4);
  perform set_config('request.jwt.claims', '', true);
end $$;
select is((select engagement_id from public.session_leaders where session_id = pg_temp.session_of(4)), pg_temp.u(601),
          'Rita states the engagement she gives Clara''s appointment under');
select is(pg_temp.placed(4) || ' ' || coalesce(pg_temp.way(2, 4), 'null'), 'Rita by 4 appointment_upcoming',
          'she stands there as before and reads');

-- ── moved to another time ──
select is((pg_temp.run_as(11, format('select public.reschedule_appointment_once(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(931),
            (select id from public.session_bookings where member_id = pg_temp.u(211)), pg_temp.u(502), pg_temp.at(16)))::jsonb ->> 'state'),
          'booked', 'Gil moves his appointment to 16:00');
select is(pg_temp.way(2, 11), 'appointment_upcoming', 'Rita led it when it was booked and leads it at its new time: she reads');
select is(pg_temp.placed(11), 'Rita by 11', 'and stands there by his booking');

-- ── a manager who gives their first class ──
select is(pg_temp.way(9, 7), null, 'Nils is no practitioner and reads nothing');
select isnt(left(pg_temp.run_as(9, format('select public.session_first_class_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(941),
    jsonb_build_object('service', jsonb_build_object('name', 'Vinyasa', 'price_cents', 1800, 'supply_class', 'general',
        'duration_minutes', 60, 'usual_capacity', 12), 'weekdays', jsonb_build_array(2),
      'entry', jsonb_build_object('practitioner_id', 'me', 'room_id', null, 'starts_local', '20:30', 'duration_minutes', 60,
        'capacity', 12, 'valid_from', pg_temp.d(), 'valid_until', pg_temp.d() + 20, 'dst_policy', 'earlier')))), 3), 'ERR',
          'Nils puts his first class on the timetable');
select is((select member_id from public.session_practitioners where workspace_id = pg_temp.u(101) and display_name = 'Nils'), pg_temp.u(209),
          'and is its teacher with his own account');
create function pg_temp.nils() returns uuid language sql stable as $f$
  select id from public.session_practitioners where member_id = pg_temp.u(209)
$f$;
grant execute on function pg_temp.nils() to authenticated;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.nils(), pg_temp.u(301));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
values (pg_temp.u(101), pg_temp.nils(), extract(isodow from pg_temp.d())::int, '08:00', '20:00', true);
select is(pg_temp.hand(9, 942, 7, pg_temp.nils()) || ' ' || coalesce(pg_temp.way(9, 7), 'null'), 'Nils null',
          'he takes over Eva''s appointment: he teaches it and does not read');
select is(pg_temp.hand(3, 943, 10, pg_temp.nils()) || ' ' || coalesce(pg_temp.way(9, 10), 'null'), 'Nils appointment_upcoming',
          'Sam puts him on Fay''s: he teaches it and reads');

-- ── the link to the account taken back ──
update public.session_practitioners set member_id = null where id = pg_temp.u(502);
select is(concat_ws(' ', pg_temp.way(2, 4), pg_temp.way(2, 5), pg_temp.way(2, 11)), '', 'Rita, no longer linked, reads none of them');
update public.session_practitioners set member_id = pg_temp.u(202) where id = pg_temp.u(502);

-- ── the table is the server's own ──
select is(pg_temp.run_as(n, 'select count(*)::text from public.session_teacher_placements'), 'ERR 42501', who || ' cannot read it')
  from (values (4, 'a member'), (2, 'a manager'), (1, 'the owner'), (null, 'a visitor')) x(n, who);
select is(pg_temp.run_as(2, format('update public.session_teacher_placements set placed_by = null where session_id = %L returning ''ok''',
            pg_temp.session_of(7))), 'ERR 42501', 'and a manager cannot write it');
select is((select count(*)::int from public.session_teacher_placements t join public.sessions s on s.id = t.session_id
            where t.workspace_id = pg_temp.u(101) and s.origin <> 'appointment'), 0, 'a class has no row in it');
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.at(18), pg_temp.at(19), 1, 'appointment', 'scheduled');
select is((select count(*)::int from public.session_teacher_placements where session_id = pg_temp.u(701)), 1, 'an appointment has one');
delete from public.sessions where id = pg_temp.u(701);
select is((select count(*)::int from public.session_teacher_placements where session_id = pg_temp.u(701)), 0, 'which goes with it');

-- ── the appointments there were before the table ──
-- the statement of 1362 that fills the table, on appointments whose leaders were last changed by Sam, Rita and nobody signed in
create temp table stamps as select id, modified_datetime, modified_by_user from public.session_leaders where workspace_id = pg_temp.u(101);
delete from public.session_teacher_placements where workspace_id = pg_temp.u(101);
insert into public.session_teacher_placements (workspace_id, session_id, practitioner_id, placed_by, placed_at)
select l.workspace_id, l.session_id, l.practitioner_id, l.modified_by_user, l.modified_datetime
  from public.session_leaders l join public.sessions s on s.id = l.session_id
 where s.origin = 'appointment' and l.role = 'teacher' and l.workspace_id = pg_temp.u(101);
select is(concat_ws(', ', pg_temp.placed(5), pg_temp.placed(7), pg_temp.placed(10)), 'Rita by 3, Nils by 9, Nils by 3',
          'each stands there by whoever changed it last');
select is((select count(*)::int from public.session_leaders l join stamps t using (id)
            where (l.modified_datetime, l.modified_by_user) is distinct from (t.modified_datetime, t.modified_by_user)), 0,
          'and the leaders keep their stamps');

select * from finish();
rollback;
