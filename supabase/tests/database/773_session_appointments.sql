-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3637 (1176): an appointment's free times and its booking. The free times are the practitioner's hours (a dated
-- exception taken out) less what occupies them, buffers included, on the service's step, with a room of the needed kind;
-- "anyone" takes the practitioners in a fixed order. Of two people asking for one free time, one gets it and the other
-- is refused with the next free times; a class and an appointment of one practitioner exclude each other through their
-- buffers; an online service books with no room; a time off the step is refused; nobody outside the business reads the
-- free times; the appointments off refuse. Rolled back.
begin;
select plan(19);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036370' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the appointments: three days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
-- a wall time of that day, as an instant
create function pg_temp.at(p_hh text) returns timestamptz language sql stable as $$
  select (pg_temp.d() + p_hh::time) at time zone 'Europe/Paris'
$$;
-- as person n: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (nullif(d, '')::jsonb ->> 'reason'), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- as person n: the first next free time a refusal names, as a wall time
create function pg_temp.next_of(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
    v := 'booked';
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := to_char(((nullif(d, '')::jsonb -> 'next' -> 0 ->> 'starts_at')::timestamptz) at time zone 'Europe/Paris', 'HH24:MI');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'none');
end $f$;
-- the free times person n reads for a service and a practitioner (null: anyone), as wall times
create function pg_temp.times(n int, p_service int, p_practitioner uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format(
    $q$select coalesce(string_agg(to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.starts_at), '')
         from public.session_free_times_v1(%L, %L, %L, %L) f$q$,
    pg_temp.u(101), pg_temp.u(p_service), p_practitioner, pg_temp.d()))
$f$;
create function pg_temp.book_sql(p_req int, p_service int, p_practitioner uuid, p_hh text, p_member int) returns text
language sql stable as $f$
  select format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                pg_temp.u(p_service), p_practitioner, pg_temp.at(p_hh), pg_temp.u(p_member))
$f$;
-- as person n: books, then describes the session the answer names (read after the booking, in its own statement)
create function pg_temp.booked(n int, p_sql text) returns text language plpgsql volatile as $f$
declare v text; d text;
begin
  v := pg_temp.run_as(n, p_sql);
  if v not like '{%' then return v; end if;
  select format('%s %s', p.display_name, coalesce(r.name, 'no room')) into d
    from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
    left join public.session_rooms r on r.id = s.room_id
   where s.id = (v::jsonb ->> 'session_id')::uuid;
  return d;
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora, members; 5 someone of no business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'appt3637-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Appointments', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true}', '{"member": ["makeReservations"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
-- a massage of an hour, 15 minutes kept after it, offered every 30 minutes, in a treatment room; a coaching online with the
-- business's times (every 15 minutes, no buffer); a class
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_buffer_after_minutes, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'treatment', 'on_site', 15, 30),
  (pg_temp.u(302), pg_temp.u(101), 'Coaching', 0, 30, 'appointment', 1, null, 'online', null, null),
  (pg_temp.u(303), pg_temp.u(101), 'Yoga', 0, 60, 'class', 8, null, 'online', null, null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin 1', 'treatment', 1), (pg_temp.u(402), pg_temp.u(101), 'Cabin 2', 'Treatment', 1),
  (pg_temp.u(403), pg_temp.u(101), 'Hall', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Eva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(303));
-- both work 9:00 to 12:00 that weekday; Eva is away from 11:00 that day
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, null, '09:00'::time, '12:00'::time, true from unnest(array[501, 502]) p
union all
select pg_temp.u(101), pg_temp.u(502), null, pg_temp.d(), '11:00'::time, '12:00'::time, false;

select is(pg_temp.times(2, 301, pg_temp.u(501)), '09:00,09:30,10:00,10:30,11:00',
          'Ana''s free times: her hours on the service''s step, the massage fitting inside them');
select is(pg_temp.times(2, 301, pg_temp.u(502)), '09:00,09:30,10:00', 'Eva''s dated absence takes her last hour out');
select is(pg_temp.times(5, 301, null), '', 'someone of no business reads no free time');

select is(pg_temp.f(pg_temp.run_as(2, pg_temp.book_sql(901, 301, pg_temp.u(501), '09:00', 202)), 'state'), 'booked',
          'Bruno books the 9:00 with Ana');
select is((select format('%s %s %s %s', s.origin, s.capacity, r.name,
                         to_char(upper(s.occupied) at time zone 'Europe/Paris', 'HH24:MI'))
             from public.sessions s join public.session_rooms r on r.id = s.room_id
            where s.practitioner_id = pg_temp.u(501) and s.starts_at = pg_temp.at('09:00')),
          'appointment 1 Cabin 1 10:15', 'a session of capacity one in the first treatment room, occupied until its buffer ends');
select is(pg_temp.f(pg_temp.run_as(2, pg_temp.book_sql(901, 301, pg_temp.u(501), '09:00', 202)), 'replayed'), 'true',
          'the same request answers once: sent again, it is replayed');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101) and origin = 'appointment'), 1,
          'and makes no second session');
select is(pg_temp.times(2, 301, pg_temp.u(501)), '10:30,11:00',
          'the buffer after keeps 10:00 from Ana; 10:30 touches the buffer''s end and is free');

select is(pg_temp.run_as(3, pg_temp.book_sql(902, 301, pg_temp.u(501), '09:00', 203)), 'ERR DKO08 taken',
          'Clara asking for the same free time is refused');
select is(pg_temp.next_of(3, pg_temp.book_sql(903, 301, pg_temp.u(501), '09:00', 203)), '10:30',
          'and is told the next free time');
select is(pg_temp.booked(3, pg_temp.book_sql(904, 301, null, '09:00', 203)), 'Eva Cabin 2', 'with anyone, the 9:00 goes to the next practitioner in the order, in the room still free');
select is(pg_temp.run_as(4, pg_temp.book_sql(905, 301, null, '09:00', 204)), 'ERR DKO08 taken',
          'a third person finds nobody free at 9:00');
select is(pg_temp.times(2, 301, null), '10:30,11:00', 'anyone''s free times: one per start');

-- a class of Ana's at 11:45
insert into public.sessions (workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
values (pg_temp.u(101), pg_temp.u(303), pg_temp.u(501), pg_temp.at('11:45'), pg_temp.at('12:45'), 8, 'single', 'scheduled');
select is(pg_temp.times(2, 301, pg_temp.u(501)), '10:30',
          'a class of the practitioner takes the appointment whose buffer would reach into it');
select throws_ok(format($q$insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                  buffer_before_minutes, capacity, origin, state)
                        values (%L, %L, %L, %L, %L, %L, 15, 1, 'appointment', 'scheduled')$q$,
                        pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(401), pg_temp.at('10:15'), pg_temp.at('10:45')),
                 'DKO02', null, 'an appointment whose buffer before overlaps another is refused where it is written');

select is(pg_temp.booked(4, pg_temp.book_sql(906, 302, pg_temp.u(501), '10:15', 204)), 'Ana no room', 'an online service books with no room');
select is(pg_temp.run_as(4, pg_temp.book_sql(907, 301, pg_temp.u(501), '10:40', 204)), 'ERR DKO08 taken',
          'a time off the step is not a free time');

update public.workspaces set feature_flags = feature_flags || '{"sessionAppointments": false}'::jsonb where id = pg_temp.u(101);
select is(pg_temp.times(2, 301, null), '', 'the appointments off: no free time is read');
select is(pg_temp.run_as(2, pg_temp.book_sql(908, 301, null, '10:30', 202)), 'ERR DKN01', 'and none is booked');

select * from finish();
rollback;
