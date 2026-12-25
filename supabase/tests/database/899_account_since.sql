-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A teacher reads the operational record of a customer they teach. Whether the account of a teacher counts for an appointment:
-- it was linked when the appointment was booked, or somebody else linked it. session_practitioner_accounts holds who linked it
-- and when; the server's functions alone read it. A move books anew and keeps what stood before it. Rolled back.
begin;
select plan(38);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00546650' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the appointments: three days from now, on the business's calendar; an hour past 24 is on the next day
create function pg_temp.d() returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3
$$;
create function pg_temp.at(p_hour int) returns timestamptz language sql stable as $$
  select (pg_temp.d() + make_interval(hours => p_hour)) at time zone 'Europe/Paris'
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
create function pg_temp.book(c int, p_practitioner int, p_hour int, p_by int default null, p_req int default null) returns text language sql as $f$
  select x::jsonb ->> 'state' from (select pg_temp.run_as(coalesce(p_by, c), format(
    'select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(coalesce(p_req, 900 + c)), pg_temp.u(301),
    pg_temp.u(p_practitioner), pg_temp.at(p_hour), pg_temp.u(200 + c))) x) y
$f$;
-- the appointment customer c has now
create function pg_temp.session_of(c int) returns uuid language sql stable as $f$
  select b.session_id from public.session_bookings b where b.member_id = pg_temp.u(200 + c) and b.state <> 'cancelled'
$f$;
-- An hour passes: all that was asked, booked and placed so far is an hour older. One transaction has one time, and what is
-- asked here is what came first.
create function pg_temp.an_hour_passes() returns void language plpgsql as $f$
declare v_t text;
begin
  foreach v_t in array array['sessions', 'session_bookings', 'session_requests'] loop
    execute format('alter table public.%I disable trigger user', v_t);
    execute format('update public.%I set created_datetime = created_datetime - interval ''1 hour'' where workspace_id = %L', v_t, pg_temp.u(101));
    execute format('alter table public.%I enable trigger user', v_t);
  end loop;
  update public.session_teacher_placements set placed_at = placed_at - interval '1 hour' where workspace_id = pg_temp.u(101);
  update public.session_practitioner_accounts set linked_at = linked_at - interval '1 hour' where workspace_id = pg_temp.u(101);
end $f$;
-- An hour later, person n hands the appointment of customer c to a practitioner: who gives it then, or the refusal
create function pg_temp.hand(n int, p_req int, c int, p_practitioner uuid) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.an_hour_passes();
  v := pg_temp.run_as(n, format('select public.appointment_reassign_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                                pg_temp.session_of(c), p_practitioner));
  if v like 'ERR%' then return v; end if;
  return (select p.display_name from public.sessions s join public.session_practitioners p on p.id = s.practitioner_id
           where s.id = pg_temp.session_of(c));
end $f$;
-- An hour later, person n moves the appointment of customer c to a practitioner and an hour: who gives it then, or the refusal
create function pg_temp.move(n int, p_req int, c int, p_practitioner int, p_hour int) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.an_hour_passes();
  v := pg_temp.run_as(n, format('select public.reschedule_appointment_once(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    (select b.id from public.session_bookings b where b.member_id = pg_temp.u(200 + c) and b.state = 'booked'), pg_temp.u(p_practitioner),
    pg_temp.at(p_hour)));
  if v like 'ERR%' then return v; end if;
  return (select p.display_name from public.session_practitioners p where p.id = (v::jsonb ->> 'practitioner_id')::uuid);
end $f$;
-- the customer of an appointment comes and checks in with their own account
create function pg_temp.attends(c int) returns void language plpgsql as $f$
begin
  alter table public.session_bookings disable trigger user;
  update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_by = pg_temp.u(200 + c), checked_in_via = 'me'
   where member_id = pg_temp.u(200 + c) and state = 'booked';
  alter table public.session_bookings enable trigger user;
end $f$;
-- person n links teacher p to member m, or takes the link back, an hour after what came before
create function pg_temp.link(n int, p int, m int) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.an_hour_passes();
  v := pg_temp.run_as(n, format('select public.session_practitioner_account_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p),
    pg_temp.u(m), (select revision from public.session_practitioners where id = pg_temp.u(p))));
  return case when v like 'ERR%' then v else coalesce(right(v::jsonb ->> 'member_id', 3), 'nobody') end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- 1 the owner; 2 Rita, who manages services and members and reads records of the customers she teaches; 3 Sam, who manages
-- both too; 4 Clara, 5 Bea, 6 Dan, 7 Eva, 8 Fay, 9 Gil, 10 Hal, customers
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'since5466-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 10) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Practice Since', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionAppointments": true, "clientRecords": true}',
   '{"member": ["makeReservations", "readClientRecords"], "admin": ["manageServices", "manageMembers", "readClientRecords"]}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (2, 3), 'active', '2026-01-01' from generate_series(1, 10) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery,
                             session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Consultation', 0, 60, 'appointment', 1, 'online', 60);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Mila'), (pg_temp.u(502), pg_temp.u(101), 'Zoe');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(301) from unnest(array[501, 502]) p;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), extract(isodow from pg_temp.d() + i)::int, '08:00', '20:00', true
  from unnest(array[501, 502]) p, generate_series(0, 1) i;

select is(concat_ws(' ', pg_temp.book(4, 501, 9), pg_temp.book(5, 501, 10), pg_temp.book(6, 501, 11), pg_temp.book(9, 501, 12)),
          'booked booked booked booked', 'four customers book Mila, who has no account');
select is(pg_temp.way(2, 4), null, 'Rita is no teacher');

-- ── linked by oneself ──
select is(pg_temp.link(2, 501, 202), '202', 'Rita links Mila to her own account');
select is(concat_ws(' ', pg_temp.way(2, 4), pg_temp.way(2, 5)), '', 'the appointments booked before stay as they were');
select is(pg_temp.book(7, 501, 13), 'booked', 'Eva books after it');
select is(pg_temp.way(2, 7), 'appointment_upcoming', 'and is a customer she teaches');

-- ── moved by oneself, once and again ──
select is(pg_temp.move(2, 931, 4, 501, 15), 'Mila', 'Rita moves Clara''s appointment');
do $$ begin perform pg_temp.attends(4); end $$;
select is(pg_temp.way(2, 4), null, 'Clara came: the appointment was booked before the link, wherever it stands now');
select is(pg_temp.move(2, 932, 5, 501, 16), 'Mila', 'Rita moves Bea''s');
select is(pg_temp.move(2, 933, 5, 501, 17), 'Mila', 'and once more');
do $$ begin perform pg_temp.attends(5); end $$;
select is(pg_temp.way(2, 5), null, 'two moves in a row say the same');
select is(pg_temp.move(2, 934, 7, 501, 18), 'Mila', 'Rita moves Eva''s, booked after the link');
do $$ begin perform pg_temp.attends(7); end $$;
select is(pg_temp.way(2, 7), 'appointment_upcoming', 'which stays hers');
select is(pg_temp.move(3, 935, 9, 501, 19), 'Mila', 'Sam moves Gil''s, booked before the link');
select is(pg_temp.way(2, 9), 'appointment_upcoming', 'a colleague put it with the account she has by now');

-- ── given to her by a colleague since ──
select is(pg_temp.book(10, 502, 33), 'booked', 'Hal books Zoe');
select is(pg_temp.link(2, 501, null) || ' ' || pg_temp.link(2, 501, 202), 'nobody 202', 'Rita links herself anew after it');
select is(pg_temp.hand(3, 936, 10, pg_temp.u(501)), 'Mila', 'Sam gives Hal''s appointment to her');
select is(pg_temp.way(2, 10), 'appointment_upcoming', 'given by a colleague with the account she has: she teaches Hal');
select is(pg_temp.move(2, 937, 10, 501, 34), 'Mila', 'she moves it herself');
select is(pg_temp.move(2, 938, 10, 501, 35), 'Mila', 'twice');
do $$ begin perform pg_temp.attends(10); end $$;
select is(pg_temp.way(2, 10), 'appointment_upcoming', 'and he stays a customer she teaches');

-- ── taken back, and linked again ──
select is(pg_temp.link(2, 501, null), 'nobody', 'Rita takes the link back');
select is(concat_ws(' ', pg_temp.way(2, 7), pg_temp.way(2, 9), pg_temp.way(2, 10)), '', 'and teaches nobody');
select is((select count(*)::int from public.session_practitioner_accounts where practitioner_id = pg_temp.u(501)), 0, 'its row is gone');
select is(pg_temp.link(2, 501, 202), '202', 'she links herself again');
select is(pg_temp.way(2, 7), null, 'what was booked under the first link is not in the second');
select is(pg_temp.book(8, 501, 32), 'booked', 'Fay books then');
select is(pg_temp.way(2, 8), 'appointment_upcoming', 'and counts from the new link on');

-- ── linked by a colleague ──
select is(pg_temp.link(3, 501, null) || ' ' || pg_temp.link(3, 501, 202), 'nobody 202', 'Sam takes the link back and makes it');
select is(concat_ws(' ', pg_temp.way(2, 6), pg_temp.way(2, 7), pg_temp.way(2, 8)), 'appointment_upcoming appointment_upcoming appointment_upcoming',
          'somebody else linked it: the appointments before it count as the later ones do');

-- ── the links there were, and who reads the table ──
select is(pg_temp.link(3, 501, null), 'nobody', 'the link is taken back once more');
select is(pg_temp.book(3, 502, 36), 'booked', 'Sam books Zoe');
do $$ begin
  -- a link nobody is known to have made, younger than the appointment
  perform pg_temp.an_hour_passes();
  update public.session_practitioners set member_id = pg_temp.u(202) where id = pg_temp.u(502);
end $$;
select is(pg_temp.way(2, 3), null, 'nobody known is not somebody else');
select is(pg_temp.run_as(1, 'select count(*)::text from public.session_practitioner_accounts'), 'ERR 42501', 'nobody reads the table, not even the owner');
select is(has_table_privilege('anon', 'public.session_practitioner_accounts', 'select'), false, 'nor somebody who is not signed in');
select is((select has_function_privilege('authenticated', 'public.session_practitioner_account_notice(uuid, uuid, uuid, boolean)', 'execute')), false,
          'and nobody writes a notice by hand');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values (pg_temp.u(503), pg_temp.u(101), 'Ida', pg_temp.u(203));
delete from public.session_practitioners where id = pg_temp.u(503);
select is((select count(*)::int from public.session_practitioner_accounts where practitioner_id = pg_temp.u(503)), 0, 'the row goes with its teacher');

select * from finish();
rollback;
