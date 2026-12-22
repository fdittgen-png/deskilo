-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4356 (studio S19) and #3635 (studio S6): the practitioner's phone. A holder of bookOwnAppointments books an appointment
-- for a client only with the practitioner linked to them: another practitioner, or none linked, is refused in the
-- function. The client is an active person of the business or a new one with a name only: an accountless customer
-- record (no sign-in, no subscription share), made once per request. The single appointment core still decides the
-- time: an online customer asking for the same time afterwards is refused with it taken. The booking keeps who made it.
-- A client is found by name with the name only and when the caller's own practitioner last had them. The options name
-- the caller's own practitioner, or every one for whoever books for anyone. A walk-in is booked past the booking
-- window and checked in from the roster in one step; a person already booked is checked in on their own place; too
-- early nothing is written. Who books for anyone books and finds anyone; everyone else only their own clients (a record
-- they made, or a person booked with their practitioner) or a new one. Without the right, from no business or with the
-- feature off, nothing is done. Rolled back.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00043560' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the appointments: three days from now, on the business's calendar
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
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
create function pg_temp.book(n int, p_req int, p_practitioner int, p_hh text, p_member int, p_client jsonb default null)
returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.appointment_book_for_client_v1(%L, %L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(301), pg_temp.u(p_practitioner), pg_temp.at(p_hh),
    case when p_member is null then null else pg_temp.u(p_member) end, p_client))
$f$;
create function pg_temp.walk_in(n int, p_req int, p_session int, p_member int, p_client jsonb default null)
returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_walk_in_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session),
    case when p_member is null then null else pg_temp.u(p_member) end, p_client))
$f$;
create function pg_temp.clients(n int, p_query text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_clients_v1(%L, %L)::text', pg_temp.u(101), p_query))
$f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Ana's own account; 3 Clara, 4 Dora, members; 5 Eva's own account; 6 someone of no business.
-- Every member holds bookOwnAppointments through the member role: only a linked practitioner books with it.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clients4356-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Clients', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true}',
   '{"member": ["makeReservations", "bookOwnAppointments"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Clara Petit'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(206), pg_temp.u(101), null, false, false, 'exited', '2026-01-01', 'Claude Parti');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'treatment', 'on_site', 60),
  (pg_temp.u(302), pg_temp.u(101), 'Yoga', 0, 60, 'class', 2, null, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin 1', 'treatment', 1), (pg_temp.u(402), pg_temp.u(101), 'Hall', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Eva', pg_temp.u(205));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301)),
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d())::int, null, '09:00'::time, '12:00'::time, true
  from unnest(array[501, 502]) p;
-- a class of Ana's running now (started ten minutes ago, its booking closed), one in three hours, one a week ago Clara came to
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(402),
   date_trunc('minute', now()) - make_interval(mins => 10), date_trunc('minute', now()) + make_interval(mins => 50), 2, 'single', 'scheduled'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(402),
   date_trunc('minute', now()) + make_interval(hours => 3), date_trunc('minute', now()) + make_interval(hours => 4), 2, 'single', 'scheduled'),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(402),
   date_trunc('minute', now()) - make_interval(days => 7), date_trunc('minute', now()) - make_interval(days => 7) + make_interval(hours => 1),
   2, 'single', 'completed');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(703), pg_temp.u(203), 'attended'),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(701), pg_temp.u(204), 'booked');

-- ── booking for a client ──
select is(pg_temp.book(2, 901, 502, '09:00', 203), 'ERR DKO08 own_only', 'Ana books no appointment with Eva');
select is(pg_temp.book(4, 902, 501, '09:00', 203), 'ERR DKO08 own_only', 'nor does Dora, holding the right but no practitioner');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101) and origin = 'appointment'), 0,
          'and nothing was booked');
select is(pg_temp.f(pg_temp.book(2, 903, 501, '09:00', 203), 'state'), 'booked', 'Ana books Clara with herself at 9:00');
select is((select format('%s %s', p.display_name, m.managed_name) from public.sessions s
             join public.session_practitioners p on p.id = s.practitioner_id
             join public.session_bookings b on b.session_id = s.id join public.members m on m.id = b.member_id
            where s.workspace_id = pg_temp.u(101) and s.origin = 'appointment'), 'Ana Clara Petit',
          'the appointment is Ana''s, for Clara');
select is((select b.created_by_user from public.session_bookings b join public.sessions s on s.id = b.session_id
            where s.origin = 'appointment' and s.workspace_id = pg_temp.u(101)), pg_temp.u(2),
          'the booking keeps who made it: the practitioner');
select is(pg_temp.f(pg_temp.book(2, 903, 501, '09:00', 203), 'replayed'), 'true', 'the same request answers once more');
select is((select count(*)::int from public.sessions where workspace_id = pg_temp.u(101) and origin = 'appointment'), 1,
          'without a second appointment');
select is(pg_temp.book(2, 903, 501, '10:00', 203), 'ERR DKO10', 'the same request id for another time is refused');
select is(pg_temp.run_as(4, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
          pg_temp.u(904), pg_temp.u(301), pg_temp.u(501), pg_temp.at('09:00'), pg_temp.u(204))), 'ERR DKO08 taken',
          'Dora asking online for the time Ana took is refused');
select set_config('t.new', pg_temp.book(2, 905, 501, '10:00', null, '{"first_name": "Zoé", "last_name": "Neuve"}'), false);
select is(pg_temp.f(current_setting('t.new'), 'client'), 'Zoé NEUVE', 'a new client with a name only is booked');
select is((select format('%s %s %s %s', m.origin, m.status, (m.user_id is null)::text, m.subscription_pct) from public.members m
            where m.id = (current_setting('t.new')::jsonb ->> 'member_id')::uuid), 'guest active true 0',
          'as an accountless customer record: no sign-in, no subscription share');
select is(pg_temp.f(pg_temp.book(2, 905, 501, '10:00', null, '{"first_name": "Zoé", "last_name": "Neuve"}'), 'replayed'),
          'true', 'sent again, the request makes no second client');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and origin = 'guest'), 1,
          'one client record');
select is(pg_temp.book(2, 906, 501, '11:00', null, '{"first_name": " ", "last_name": ""}'), 'ERR DKO08 client_name',
          'a new client needs a name');
select is(pg_temp.book(2, 907, 501, '11:00', 206), 'ERR DKO08 not_allowed', 'a person who left is booked by nobody');
select is(pg_temp.book(6, 908, 501, '11:00', 203), 'ERR DKN01', 'someone of no business books nothing');
select is(pg_temp.book(2, 909, 501, '11:00', 205), 'ERR DKO08 not_allowed',
          'Ana books nobody who is not her client: Eva was never booked with her');
select is(pg_temp.f(pg_temp.book(2, 910, 501, '11:00', null, null), 'state'), 'ERR DKO08 client_name',
          'nor nobody at all');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.appointment_book_for_client_v1(%L, %L, %L, %L, %L, %L)::text',
          pg_temp.u(101), pg_temp.u(917), pg_temp.u(301), pg_temp.u(501), pg_temp.at('11:00'),
          current_setting('t.new')::jsonb ->> 'member_id')), 'state'), 'booked',
          'the client Ana made is hers: she books Zoé again');

-- ── the options and finding a client ──
select is(pg_temp.run_as(2, format($q$select string_agg(p ->> 'name', ',') from jsonb_array_elements(
          public.session_book_for_client_options_v1(%L) -> 0 -> 'practitioners') p$q$, pg_temp.u(101))), 'Ana',
          'Ana is offered herself only');
select is(pg_temp.run_as(1, format($q$select string_agg(p ->> 'name', ',') from jsonb_array_elements(
          public.session_book_for_client_options_v1(%L) -> 0 -> 'practitioners') p$q$, pg_temp.u(101))), 'Ana,Eva',
          'the owner books for any practitioner');
select is(pg_temp.run_as(2, format('select jsonb_array_length(public.session_book_for_client_options_v1(%L))::text',
          pg_temp.u(101))), '1', 'a class is not an appointment: one service');
select set_config('t.c', pg_temp.clients(2, 'cla'), false);
select is(jsonb_array_length(current_setting('t.c')::jsonb), 1, 'Ana finds Clara by a part of her name, not the person who left');
select ok((current_setting('t.c')::jsonb -> 0 ->> 'last_with_me') is not null, 'with when Ana last had her');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(current_setting('t.c')::jsonb -> 0) k),
          'last_with_me,member_id,name', 'and nothing else of her: no balance, no record');
select is(pg_temp.clients(5, 'clara'), '[]', 'Eva never had Clara: she does not find her');
select is(pg_temp.run_as(1, format($q$select public.session_clients_v1(%L, 'clara') -> 0 ->> 'last_with_me'$q$,
          pg_temp.u(101))), 'null', 'the owner finds her, never having had her');
select is(pg_temp.clients(2, 'zo')::jsonb -> 0 ->> 'name', 'Zoé NEUVE', 'Ana finds the client she made');
select is(pg_temp.clients(2, 'c'), '[]', 'one letter finds nobody');

-- ── a walk-in ──
select is(pg_temp.walk_in(2, 911, 701, 203), 'ERR DKN01', 'checking people in needs its right');
select is(pg_temp.f(pg_temp.walk_in(1, 912, 701, 203), 'state'), 'attended', 'Clara walks in after the booking closed');
select is((select state || ':' || checked_in_via from public.session_bookings
            where session_id = pg_temp.u(701) and member_id = pg_temp.u(203)), 'attended:roster', 'booked and checked in');
select is(pg_temp.f(pg_temp.walk_in(1, 912, 701, 203), 'replayed'), 'true', 'the same request answers once more');
select is(pg_temp.f(pg_temp.walk_in(1, 913, 701, 204), 'state'), 'attended', 'Dora, already booked, is checked in');
select is((select count(*)::int from public.session_bookings where session_id = pg_temp.u(701) and member_id = pg_temp.u(204)),
          1, 'on her own place, never booked twice');
select is(pg_temp.walk_in(1, 914, 701, null, '{"first_name": "Yann"}'), 'ERR DKO08 full',
          'the class holds two: a third person is refused');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and managed_name = 'Yann'), 0,
          'and no client record was made for them');
select is(pg_temp.walk_in(1, 915, 702, 203), 'ERR DKO14 too_early', 'three hours before the start is too early');
update public.workspaces set role_permissions = '{"member": ["makeReservations", "bookOwnAppointments", "checkInSessions"]}'
 where id = pg_temp.u(101);
select is(pg_temp.walk_in(2, 918, 701, 205), 'ERR DKO08 not_allowed',
          'checking in at the door, Ana books nobody who is not her client into the class');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.walk_in(1, 916, 701, 205), 'ERR DKN01', 'the sessions off, nobody walks in');

select * from finish();
rollback;
