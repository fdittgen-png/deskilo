-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3637 (1182): a shared room in an appointment's free times. A room linked to a place that members also book is taken
-- while a booking of that place, or of a place above or below it, meets the occupied range, buffers included; the free
-- times say so, and the booking refuses the same time. A booking of a place elsewhere takes nothing; a cancelled booking
-- frees the time again. With a second room of the kind free, the time is offered and the booking goes to that room.
-- The calculation reads every booking with its definer's rights (460 lists it), so it is the service role's only, and
-- what a member reads of it is start times: a booking the member may not see still takes its time, and no column of
-- the result names a booking, a person or a title. Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036371' || lpad(n::text, 4, '0'))::uuid;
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
-- the free times of a service (the massage) with a practitioner (Ana) that day, as person 2 reads them, as wall times
create function pg_temp.times(p_service int default 301, p_practitioner int default 501) returns text language sql as $f$
  select pg_temp.run_as(2, format(
    $q$select coalesce(string_agg(to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.starts_at), '')
         from public.session_free_times_v1(%L, %L, %L, %L) f$q$,
    pg_temp.u(101), pg_temp.u(p_service), pg_temp.u(p_practitioner), pg_temp.d()))
$f$;
create function pg_temp.book_sql(p_req int, p_hh text) returns text language sql stable as $f$
  select format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                pg_temp.u(301), pg_temp.u(501), pg_temp.at(p_hh), pg_temp.u(202))
$f$;
-- as person 2: books, then names the session's practitioner and room (read after the booking, in its own statement)
create function pg_temp.booked(p_sql text) returns text language plpgsql volatile as $f$
declare v text; d text;
begin
  v := pg_temp.run_as(2, p_sql);
  if v not like '{%' then return v; end if;
  select format('%s %s', p.display_name, coalesce(r.name, 'no room')) into d
    from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
    left join public.session_rooms r on r.id = s.room_id
   where s.id = (v::jsonb ->> 'session_id')::uuid;
  return d;
end $f$;
-- a place booking that day, of [kind] [id], from [hh] to [hh], by member [m]
create function pg_temp.place(p_res int, p_kind text, p_id int, p_from text, p_to text, p_member int) returns void
language plpgsql as $f$
begin
  execute format('insert into public.reservations (id, workspace_id, member_id, %I, starts_at, ends_at) values ($1, $2, $3, $4, $5, $6)',
                 p_kind || '_id')
    using pg_temp.u(p_res), pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(p_id), pg_temp.at(p_from), pg_temp.at(p_to);
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora, members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'room3637-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Shared Rooms', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true}', '{"member": ["makeReservations"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
-- the level L holds the office O (its table D, its seat S) and the office O2 (its table D2, its seat S2)
insert into public.levels (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(601), 'O', 0, 0, 10, 10),
  (pg_temp.u(605), pg_temp.u(101), pg_temp.u(601), 'O2', 20, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u(603), pg_temp.u(101), pg_temp.u(602), 1, 1, 4, 2),
  (pg_temp.u(606), pg_temp.u(101), pg_temp.u(605), 21, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  (pg_temp.u(604), pg_temp.u(101), pg_temp.u(603), 1, 1),
  (pg_temp.u(607), pg_temp.u(101), pg_temp.u(606), 21, 1);
-- a massage of an hour, 15 minutes kept after it, offered every hour, in a treatment room; Cabin A is the office O
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_buffer_after_minutes, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'treatment', 'on_site', 15, 60);
insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin A', 'treatment', 1, 'office', pg_temp.u(602));
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- Ana works 9:00 to 12:00 that weekday
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
values (pg_temp.u(101), pg_temp.u(501), extract(isodow from pg_temp.d())::int, null, '09:00'::time, '12:00'::time, true);

select is(pg_temp.times(), '09:00,10:00,11:00', 'nothing booked: Ana''s hours on the step, in the shared room');

do $$ begin perform pg_temp.place(701, 'seat', 604, '10:00', '11:00', 203); end $$;
select is(pg_temp.times(), '11:00',
          'a booking of a seat inside the room''s office takes 10:00, and 9:00 whose buffer after reaches into it');
select is(pg_temp.run_as(2, pg_temp.book_sql(901, '10:00')), 'ERR DKO08 taken',
          'and the booking refuses the time the free times do not offer');

do $$ begin perform pg_temp.place(702, 'seat', 607, '09:00', '10:00', 204); end $$;
select is(pg_temp.times(), '11:00', 'a booking of a seat in another office takes nothing from the room');

do $$ begin perform pg_temp.place(703, 'level', 601, '11:00', '12:00', 202); end $$;
select is(pg_temp.times(), '', 'a booking of the level above the room''s office takes 11:00');

update public.reservations set status = 'cancelled' where id = pg_temp.u(703);
select is(pg_temp.times(), '11:00', 'the level''s booking cancelled, 11:00 is free again');
update public.reservations set status = 'cancelled' where id = pg_temp.u(701);
select is(pg_temp.times(), '09:00,10:00,11:00', 'the seat''s booking cancelled, 9:00 and 10:00 are free again');

-- the seat booked again from 10:00 to 11:00; Cabin B is the office O2, whose seat is booked from 9:00 to 10:00
do $$ begin perform pg_temp.place(704, 'seat', 604, '10:00', '11:00', 203); end $$;
insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id) values
  (pg_temp.u(402), pg_temp.u(101), 'Cabin B', 'treatment', 1, 'office', pg_temp.u(605));
select is(pg_temp.times(), '10:00,11:00',
          'with a second room of the kind, 10:00 is offered in it; 9:00 meets a booking in each room''s office');
select is(pg_temp.booked(pg_temp.book_sql(902, '10:00')), 'Ana Cabin B',
          'the 10:00 is booked in the room whose place is free, past the first room by name');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101) and room_id = pg_temp.u(401)), 0,
          'and no session is written in the room whose place is booked');

-- ── the calculation is the service role's; a member reads start times ──
select is(has_function_privilege(r, 'public.session_free_times_core(uuid,uuid,uuid,date)', 'execute'), false,
          'the calculation is not executable by ' || r)
  from unnest(array['public', 'anon', 'authenticated']) r;
select is(pg_get_function_result('public.session_free_times_v1(uuid,uuid,uuid,date)'::regprocedure),
          'TABLE(practitioner_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone)',
          'a member reads a practitioner and a start and an end: no booking, no person, no title');

-- a floor next door whose studio is rented to Clara alone; Cabin C, the studio, is the room of a facial Eva gives
insert into public.levels (id, workspace_id, name, kind) values (pg_temp.u(611), pg_temp.u(101), 'Next door', 'external');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(612), pg_temp.u(101), pg_temp.u(611), 'Studio', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(613), pg_temp.u(101), pg_temp.u(612), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u(614), pg_temp.u(101), pg_temp.u(613), 1, 1);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(801), pg_temp.u(101), 'SUP-3637', 'Next door');
insert into public.room_rentals (id, workspace_id, office_id, supplier_id, available_from, currency, status) values
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(612), pg_temp.u(801), '2026-01-01', 'EUR', 'active');
insert into public.room_rental_audience (workspace_id, rental_id, member_id) values (pg_temp.u(101), pg_temp.u(802), pg_temp.u(203));
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_buffer_after_minutes, session_step_minutes) values
  (pg_temp.u(302), pg_temp.u(101), 'Facial', 0, 60, 'appointment', 1, 'facial', 'on_site', 15, 60);
insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id) values
  (pg_temp.u(403), pg_temp.u(101), 'Cabin C', 'facial', 1, 'office', pg_temp.u(612));
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(502), pg_temp.u(101), 'Eva');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
values (pg_temp.u(101), pg_temp.u(502), extract(isodow from pg_temp.d())::int, null, '09:00'::time, '12:00'::time, true);
select is(pg_temp.times(302, 502), '09:00,10:00,11:00', 'Eva''s facial in the rented studio: every hour free');

do $$ begin perform pg_temp.place(705, 'seat', 614, '09:00', '10:00', 203); end $$;
select is(pg_temp.run_as(2, format('select count(*)::text from public.reservations where id = %L', pg_temp.u(705))), '0',
          'Bruno, outside the studio''s audience, does not see Clara''s booking of its seat');
select is(pg_temp.run_as(3, format('select count(*)::text from public.reservations where id = %L', pg_temp.u(705))), '1',
          'Clara sees her own booking');
select is(pg_temp.times(302, 502), '10:00,11:00',
          'and the booking Bruno cannot see still takes 9:00 from the times he reads, naming nothing of it');

select * from finish();
rollback;
