-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A class place that was attended keeps its record: a place marked attended or as a no-show is not cancelled before the
-- business corrected the attendance, a class that has begun is no longer cancelled by the person, and a cancellation in
-- time gives everything back as before. Rolled back.
begin;
select plan(32);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009631' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its reason (or its detail)
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.') else p end
$f$;
create function pg_temp.book(n int, p_req int, p_session int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member)))
$f$;
-- a person walks in: a member of the business, or somebody new by name
create function pg_temp.walk(n int, p_req int, p_session int, p_member int, p_name text default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_walk_in_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member),
    case when p_name is not null then jsonb_build_object('first_name', p_name) end))
$f$;
-- the live booking of member [p_member] in class [p_session]
create function pg_temp.b(p_session int, p_member int) returns uuid language sql stable as $f$
  select id from public.session_bookings where session_id = pg_temp.u(p_session) and member_id = pg_temp.u(p_member)
     and state <> 'cancelled'
$f$;
create function pg_temp.settle(n int, p_req int, p_booking uuid, p_how text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_place_settle_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_booking, p_how))
$f$;
-- one place of the roster of [p_session] as person [n] reads it, without what names the person
create function pg_temp.place(n int, p_session int, p_booking uuid) returns jsonb language sql as $f$
  select p from jsonb_array_elements(pg_temp.run_as(n, format('select public.session_roster_v1(%L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_session)))::jsonb -> 'places') p where p ->> 'booking_id' = p_booking::text
$f$;
-- how many places of [p_session] the owner sees open, and for how much
create function pg_temp.open_of(p_session int) returns text language sql as $f$
  select count(p ->> 'open_minor') || ' ' || coalesce(sum((p ->> 'open_minor')::int), 0)
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.session_roster_v1(%L, %L)::text',
      pg_temp.u(101), pg_temp.u(p_session)))::jsonb -> 'places') p
$f$;
create function pg_temp.cancel(n int, p_req int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_booking))
$f$;
create function pg_temp.left_on(p_member int) returns int language sql stable as $f$
  select sessions_left from public.session_entitlements where member_id = pg_temp.u(p_member) and unit = 'session'
$f$;
create function pg_temp.invoices() returns int language sql stable as $f$
  select count(*)::int from public.invoices where workspace_id = pg_temp.u(101) and credit_of_invoice_id is null
$f$;
create function pg_temp.credits() returns text language sql stable as $f$
  select count(*) || ' ' || coalesce(sum(total_cents), 0) from public.invoices
   where workspace_id = pg_temp.u(101) and credit_of_invoice_id is not null
$f$;
-- the assistant of person [n] adds a walk-in: the status of its answer and the reason of a refusal
create function pg_temp.assistant(n int, p_req int, p_session int, p_member int) returns text language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'client_id', 'claude-test',
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')))::text, true);
  v := public.mcp_op_add_walk_in(jsonb_populate_record(null::public.mcp_call_context,
         jsonb_build_object('workspace_id', pg_temp.u(101), 'member_id', pg_temp.u(200 + n), 'request_id', pg_temp.u(p_req))),
         jsonb_build_object('session_id', pg_temp.u(p_session), 'member_id', pg_temp.u(p_member)));
  perform set_config('request.jwt.claims', '', true);
  return (v ->> 'status') || coalesce(' ' || (v -> 'data' ->> 'reason'), '');
end $f$;
create function pg_temp.features(p_flags jsonb) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || p_flags where id = pg_temp.u(101)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Camille with a pass of ten; 3 Nora and 5 Paul with nothing; 4 the reception (roster, check-in, bookings);
-- 6 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'attended9631-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Attended Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"], "admin": ["viewRoster", "checkInSessions", "manageReservations"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), '{"services": true, "sessions": true}',
   '{}', 'vat_registered', '', '', '', '', '', '', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
-- no approval policy: an invoice is issued and voided at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 4, 6), 'active',
       '2026-01-01' from generate_series(1, 6) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(1, 5) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yin yoga', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12),
  (pg_temp.u(403), pg_temp.u(101), 'Studio 3', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben'), (pg_temp.u(503), pg_temp.u(101), 'Cleo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(501, 503) p, generate_series(301, 302) s;
-- 701 under way at 2000; 702 under way, booked before the class had a price; 703 an appointment under way; 704 in twenty
-- minutes; 705, 706 and 707 in two, three and four days; 708 ended long ago and not yet closed
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(v.svc), pg_temp.u(500 + v.who), pg_temp.u(400 + v.who),
       date_trunc('minute', now()) + v.at, date_trunc('minute', now()) + v.at + interval '1 hour', case when v.svc = 302 then 1 else 12 end,
       case when v.svc = 302 then 'appointment' else 'single' end, 'scheduled', v.price, case when v.price is not null then 'EUR' end
  from (values (701, 301, 1, interval '-10 minutes', 2000), (702, 301, 2, interval '-10 minutes', null),
               (703, 302, 3, interval '-10 minutes', 6000), (704, 301, 1, interval '80 minutes', 2000),
               (705, 301, 1, interval '2 days', 2000), (706, 301, 1, interval '3 days', 2000), (707, 301, 1, interval '4 days', 2000),
               (708, 301, 1, interval '-3 days', 2000)) v(id, svc, who, at, price);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
-- [p_member] holds a pass of ten classes from now on
create function pg_temp.give_pass(p_member int) returns void language sql as $f$
  insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, granted_by_member_id, grant_reason)
  values (pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(901),
          '{"kind": "session_pass", "name": "Ten classes", "sessions": 10, "category_ids": []}', 10,
          public.workspace_today(pg_temp.u(101)) - 10, public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant',
          pg_temp.u(201), 'welcome')
$f$;
do $$ begin perform pg_temp.give_pass(202); end $$;


-- person [n]'s assistant cancels [p_booking]: the status of its answer and the reason of a refusal
create function pg_temp.assistant_cancels(n int, p_req int, p_booking uuid) returns text language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'client_id', 'claude-test',
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')))::text, true);
  v := public.mcp_op_cancel_session_booking(jsonb_populate_record(null::public.mcp_call_context,
         jsonb_build_object('workspace_id', pg_temp.u(101), 'member_id', pg_temp.u(200 + n), 'request_id', pg_temp.u(p_req))),
         jsonb_build_object('booking_id', p_booking));
  perform set_config('request.jwt.claims', '', true);
  return (v ->> 'status') || coalesce(' ' || (v -> 'data' ->> 'reason'), '');
end $f$;
create function pg_temp.mark(p_req int, p_booking uuid, p_came boolean) returns text language sql as $f$
  select pg_temp.run_as(4, format('select public.session_mark_attendance_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_booking, p_came))
$f$;
-- what the business still holds: the classes left on Camille's pass, and the credit notes written
create function pg_temp.held() returns text language sql stable as $f$
  select pg_temp.left_on(202) || ' left, credits ' || pg_temp.credits()
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 705, 706 and 707 each hold Nora, whose place is invoiced, and Camille, whose pass paid
do $$ begin
  for i in 5..7 loop
    perform pg_temp.book(4, 1000 + i, 700 + i, 203);
    perform pg_temp.book(4, 1010 + i, 700 + i, 202);
    perform pg_temp.settle(1, 1020 + i, pg_temp.b(700 + i, 203), 'invoice');
  end loop;
end $$;
select is(pg_temp.invoices() || ' invoices, ' || pg_temp.held(), '3 invoices, 7 left, credits 0 0', 'three classes, each paid once by each person');
update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_via = 'roster' where session_id = pg_temp.u(705);
update public.session_bookings set state = 'no_show' where session_id = pg_temp.u(706);
-- 707 began ten minutes ago, under rules that name no deadline; the class seeded for that hour makes way
delete from public.sessions where id = pg_temp.u(701);
update public.sessions set starts_at = now() - interval '10 minutes', ends_at = now() + interval '50 minutes' where id = pg_temp.u(707);
update public.session_bookings set cancel_deadline = null where session_id = pg_temp.u(707);

-- ── a place marked attended or as a no-show ──
select is(pg_temp.cancel(3, 1100, pg_temp.b(705, 203)), 'ERR DKO09 attendance_marked', 'Nora cannot cancel the class she attended');
select is(pg_temp.cancel(2, 1101, pg_temp.b(705, 202)), 'ERR DKO09 attendance_marked', 'nor Camille hers');
select is(pg_temp.cancel(4, 1102, pg_temp.b(705, 203)), 'ERR DKO09 attendance_marked', 'the business corrects the attendance first');
select is(pg_temp.run_as(4, format('select public.session_cancel_for_business_v1(%L, %L, %L, 0)::text', pg_temp.u(101), pg_temp.u(1103),
            pg_temp.b(705, 203))), 'ERR DKO09 attendance_marked', 'also from its own cancel sheet');
select is(pg_temp.assistant_cancels(3, 1104, pg_temp.b(705, 203)), 'conflict attendance_marked', 'and an assistant is told so');
select is(pg_temp.cancel(3, 1110, pg_temp.b(706, 203)), 'ERR DKO09 attendance_marked', 'a no-show is not cancelled by the person');
select is(pg_temp.cancel(4, 1111, pg_temp.b(706, 202)), 'ERR DKO09 attendance_marked', 'nor by the business');
select is(pg_temp.assistant_cancels(2, 1112, pg_temp.b(706, 202)), 'conflict attendance_marked', 'nor by an assistant');
select is((select string_agg(distinct s.id::text || b.state, ',') from public.session_bookings b join public.sessions s on s.id = b.session_id
            where s.id in (pg_temp.u(705), pg_temp.u(706))), pg_temp.u(705) || 'attended,' || pg_temp.u(706) || 'no_show',
          'every record stands');
select is(pg_temp.held(), '7 left, credits 0 0', 'and so does what paid for the places');
select is(public.session_place_invoice_back(pg_temp.u(101), pg_temp.b(705, 203)) ->> 'given_back', 'false', 'the invoice of an attended place stands');
select is(public.session_place_invoice_back(pg_temp.u(101), pg_temp.b(706, 203)) ->> 'given_back', 'false',
          'and that of a no-show the rules charge');

-- ── a class that has begun, without a deadline ──
select is(pg_temp.cancel(3, 1120, pg_temp.b(707, 203)), 'ERR DKO09 closed', 'the person no longer cancels a class that has begun');
select is(pg_temp.assistant_cancels(2, 1121, pg_temp.b(707, 202)), 'conflict closed', 'nor does their assistant');
select is(pg_temp.held(), '7 left, credits 0 0', 'nothing comes back');
select is(pg_temp.f(pg_temp.cancel(4, 1122, pg_temp.b(707, 202)), 'side'), 'business', 'the business still cancels it');
select is(pg_temp.held(), '8 left, credits 0 0', 'and Camille has her class back');
select is(pg_temp.mark(1123, pg_temp.b(707, 203), false)::jsonb ->> 'state', 'no_show', 'Nora is marked absent by mistake');
select is(pg_temp.cancel(4, 1124, pg_temp.b(707, 203)), 'ERR DKO09 attendance_marked', 'her place is not cancelled then');
select is(pg_temp.mark(1125, pg_temp.b(707, 203), true)::jsonb ->> 'state', 'booked', 'the attendance is corrected');
select is(pg_temp.f(pg_temp.cancel(4, 1124, pg_temp.b(707, 203)), 'side'), 'business', 'and the business cancels, with the same request');
select is(pg_temp.held(), '8 left, credits 1 -2000', 'her invoice is credited whole');

-- ── in time, everything comes back ──
update public.sessions set starts_at = date_trunc('minute', now()) + interval '6 days', ends_at = date_trunc('minute', now()) + interval '6 days 1 hour'
 where id = pg_temp.u(704);
do $$ begin
  perform pg_temp.book(4, 1200, 704, 203);
  perform pg_temp.book(4, 1201, 704, 202);
  perform pg_temp.settle(1, 1202, pg_temp.b(704, 203), 'invoice');
end $$;
select is(pg_temp.held(), '7 left, credits 1 -2000', 'two people book a class in six days');
select set_config('t.nora', pg_temp.b(704, 203)::text, false);
select is(pg_temp.f(pg_temp.cancel(3, 1203, current_setting('t.nora')::uuid), 'late'), 'false', 'Nora cancels in time');
select is(pg_temp.f(pg_temp.cancel(3, 1203, current_setting('t.nora')::uuid), 'state'), 'cancelled', 'the answer lost and asked again is the same');
select is(pg_temp.assistant_cancels(2, 1204, pg_temp.b(704, 202)), 'completed', 'Camille''s assistant cancels in time');
select is(pg_temp.held(), '8 left, credits 2 -4000', 'the class and the invoice both come back');

-- ── which cancelled place has its invoice credited ──
do $$ begin
  perform pg_temp.book(4, 1300, 704, 205);
  perform pg_temp.settle(1, 1301, pg_temp.b(704, 205), 'invoice');
end $$;
select set_config('t.paul', pg_temp.b(704, 205)::text, false);
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values
  (pg_temp.u(101), pg_temp.u(301), 91, '{"late_cost": "nothing"}'), (pg_temp.u(101), pg_temp.u(301), 92, '{"late_cost": "credit"}');
update public.session_bookings set state = 'cancelled', cancelled_at = now(), cancelled_late = true, cancelled_side = 'person', rule_version = 92
 where id = current_setting('t.paul')::uuid;
select is(public.session_place_invoice_back(pg_temp.u(101), current_setting('t.paul')::uuid) ->> 'given_back', 'false',
          'a late cancellation the rules charge stays invoiced');
update public.session_bookings set cancelled_late = false, cancelled_at = now() + interval '7 days' where id = current_setting('t.paul')::uuid;
select is(public.session_place_invoice_back(pg_temp.u(101), current_setting('t.paul')::uuid) ->> 'given_back', 'false',
          'so does a place the person left after the start');
update public.session_bookings set cancelled_late = true, cancelled_at = now(), rule_version = 91 where id = current_setting('t.paul')::uuid;
select is(public.session_place_invoice_back(pg_temp.u(101), current_setting('t.paul')::uuid) ->> 'given_back', 'true',
          'a late cancellation the rules make free is credited');
do $$ begin
  perform pg_temp.book(4, 1310, 704, 203);
  perform pg_temp.settle(1, 1311, pg_temp.b(704, 203), 'invoice');
  perform public.session_booked_call_off(s) from public.sessions s where s.id = pg_temp.u(704);
end $$;
select is(pg_temp.credits(), '4 -8000', 'a class the business calls off is credited, whatever the hour');

select * from finish();
rollback;
