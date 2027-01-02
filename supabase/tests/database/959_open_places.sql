-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A class place nobody paid for: left open by the desk and the door only, seen by whoever manages the billing or the
-- services, settled once by a pass or by one invoice, open again after a void, owed by nobody once it is cancelled in
-- time. The minimum number of people counts who is checked in. Rolled back.
begin;
select plan(80);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009592' || lpad(n::text, 4, '0'))::uuid;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'openplace9592-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Open Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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

-- ── the door: nobody is stopped for a missing pass ──
do $$ begin
  for i in 1..4 loop perform set_config('t.w' || i, pg_temp.walk(4, 1000 + i, 701, null, 'Walk-in ' || i), true); end loop;
end $$;
select is(pg_temp.f(current_setting('t.w1'), 'state'), 'attended', 'somebody without a pass is let in');
select is(pg_temp.open_of(701), '4 8000', 'four walk-ins on a class at 20.00 are 80.00 open');
select is(pg_temp.f(pg_temp.walk(4, 1005, 701, 202), 'state'), 'attended', 'Camille walks in with her pass');
select is(pg_temp.left_on(202), 9, 'the pass is tried first and goes from 10 to 9');
select is(pg_temp.open_of(701), '4 8000', 'and her place is not open');
select is(pg_temp.place(1, 701, pg_temp.b(701, 202)) -> 'paid_by', '{"kind": "session_pass", "name": "Ten classes", "left": 9}'::jsonb,
          'the roster says what paid it, and what is left');

-- ── who reads it ──
select is(pg_temp.place(4, 701, pg_temp.b(701, 202)) ?| array['open_minor', 'currency', 'paid_by', 'pass_held'], false,
          'the reception reads no amount and not what paid');
select is(pg_temp.place(4, 701, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid) ?| array['open_minor', 'currency', 'paid_by', 'pass_held'],
          false, 'nor any trace of an open place');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "manageServices"]}' where id = pg_temp.u(101);
select is(pg_temp.place(4, 701, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid) ->> 'open_minor', '2000',
          'whoever manages the services reads the amount');
select is(pg_temp.settle(4, 1100, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'invoice'), 'ERR DKN01',
          'but issues no invoice without the right to');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "manageBilling"]}' where id = pg_temp.u(101);
select is(pg_temp.place(4, 701, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid) ->> 'open_minor', '2000',
          'so does whoever manages the billing');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "checkInSessions", "manageReservations"]}'
 where id = pg_temp.u(101);
select is(pg_temp.settle(4, 1101, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'pass'), 'ERR DKN01', 'the reception settles nothing');
select is(pg_temp.settle(3, 1102, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'pass'), 'ERR DKN01', 'nor does a member');
select is(pg_temp.settle(6, 1103, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'invoice'), 'ERR DKN01',
          'nor the owner of another business');
select is(pg_temp.run_as(6, format('select public.session_place_settle_v1(%L, %L, %L, %L)::text', pg_temp.u(102), pg_temp.u(1104),
            pg_temp.f(current_setting('t.w1'), 'booking_id'), 'invoice')), 'ERR DKO14 unknown',
          'and in their own business the place is unknown');

-- ── one invoice ──
select set_config('t.i1', pg_temp.settle(1, 1110, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'invoice'), false);
select is(pg_temp.f(current_setting('t.i1'), 'paid_by.kind'), 'invoice', 'the owner charges the class');
select is(pg_temp.open_of(701), '3 6000', 'one settled leaves 60.00 open');
select is((select total_cents || ' ' || (vat_totals -> 0 ->> 'net_cents') || ' ' || (vat_totals -> 0 ->> 'vat_cents')
             from public.invoices where id = pg_temp.f(current_setting('t.i1'), 'paid_by.invoice_id')::uuid), '2000 1667 333',
          'the invoice is 20.00, of which 16.67 net and 3.33 VAT at 20%');
select is(pg_temp.settle(1, 1110, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'invoice')::jsonb #>> '{paid_by,invoice_id}',
          pg_temp.f(current_setting('t.i1'), 'paid_by.invoice_id'), 'the answer lost and asked again is the same invoice');
select is(pg_temp.settle(1, 1111, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'invoice')::jsonb #>> '{paid_by,invoice_id}',
          pg_temp.f(current_setting('t.i1'), 'paid_by.invoice_id'), 'and so it is under another request');
select is(pg_temp.invoices(), 1, 'one invoice was issued');
select is(pg_temp.settle(1, 1112, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'pass'), 'ERR DKO14 settled',
          'a pass for a place invoiced is refused');
select is(pg_temp.settle(1, 1110, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid, 'invoice'), 'ERR DKO10',
          'a request id names one settlement');

-- ── a void opens the place again ──
select is(pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.f(current_setting('t.i1'), 'paid_by.invoice_id'))), '',
          'the invoice is voided');
select is(pg_temp.open_of(701), '4 8000', 'the place is open again');
select set_config('t.i2', pg_temp.settle(1, 1113, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid, 'invoice'), false);
select isnt(pg_temp.f(current_setting('t.i2'), 'paid_by.invoice_id'), pg_temp.f(current_setting('t.i1'), 'paid_by.invoice_id'),
          'and is charged anew by an invoice of its own');
-- ── a credit note is a decision that nothing is owed ──
select matches(pg_temp.run_as(1, format('select public.invoice_credit_note_whole_core(%L, %L, m, %L)::text from public.members m where m.id = %L',
          pg_temp.u(101), pg_temp.f(current_setting('t.i2'), 'paid_by.invoice_id'), pg_temp.u(1114), pg_temp.u(201))), '^ERR 42501',
          'the credit of a whole invoice is no call of a client');
do $$ begin
  perform public.invoice_credit_note_whole_core(pg_temp.u(101), pg_temp.f(current_setting('t.i2'), 'paid_by.invoice_id')::uuid,
    (select m from public.members m where m.id = pg_temp.u(201)), pg_temp.u(1115));
end $$;
select is(pg_temp.open_of(701), '3 6000', 'a credited invoice does not open the place again');
select is(pg_temp.place(1, 701, pg_temp.f(current_setting('t.w1'), 'booking_id')::uuid) #>> '{paid_by,credited}', 'true',
          'the roster says that it was credited');

-- ── a pass settles ──
select is(pg_temp.settle(1, 1120, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid, 'pass'), 'ERR DKO03 nothing_to_take',
          'somebody who holds nothing cannot pay with a pass');
select is(pg_temp.place(1, 701, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid) ->> 'pass_held', 'false', 'and the roster offers none');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
                                         source_kind, granted_by_member_id, grant_reason)
select e.workspace_id, pg_temp.f(current_setting('t.w2'), 'member_id')::uuid, e.product_id, e.product, 10, e.valid_from, e.valid_until, 'active',
       'grant', e.granted_by_member_id, 'sold meanwhile' from public.session_entitlements e where e.member_id = pg_temp.u(202) and e.unit = 'session';
select is(pg_temp.place(1, 701, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid) ->> 'pass_held', 'true', 'a pass held now is offered');
select is(pg_temp.f(pg_temp.settle(1, 1121, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid, 'pass'), 'paid_by.left'), '9',
          'it pays the place and goes down by one');
select is(pg_temp.f(pg_temp.settle(1, 1122, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid, 'pass'), 'paid_by.left'), '9',
          'settled twice it takes one class');
select is(pg_temp.settle(1, 1123, pg_temp.f(current_setting('t.w2'), 'booking_id')::uuid, 'invoice'), 'ERR DKO14 settled',
          'and the place is not invoiced on top');

-- ── what an invoice needs ──
update public.members set customer_capacity = 'business' where id = pg_temp.f(current_setting('t.w3'), 'member_id')::uuid;
select matches(pg_temp.settle(1, 1130, pg_temp.f(current_setting('t.w3'), 'booking_id')::uuid, 'invoice'), '^ERR DKI01 .*buyer_address',
          'a business customer without an address is refused with what is missing');
select is(pg_temp.open_of(701), '2 4000', 'the place stays open');

-- ── the desk and the online path ──
select is(pg_temp.book(3, 1200, 705, 203), 'ERR DKO03 nothing_to_take', 'Nora, who books for herself, is refused');
select is(pg_temp.run_as(3, format('select public.class_reserve_v1(%L, %L)', pg_temp.u(101), pg_temp.u(705))) like 'ERR %', true,
          'and by the page of the classes too');
select is(pg_temp.run_as(3, format('select public.session_book_core(%L, %L, %L, false, false, null, true)::text', pg_temp.u(101),
          pg_temp.u(705), pg_temp.u(203))), 'ERR 42501', 'the way to leave a place open is no call of a client');
select is(pg_temp.book(1, 1201, 705, 201), 'ERR DKO03 nothing_to_take', 'the owner who books for himself is refused as anybody');
select is(pg_temp.f(pg_temp.book(4, 1202, 705, 203), 'state'), 'booked', 'the desk books Nora without a pass');
select is(pg_temp.open_of(705), '1 2000', 'and her place is open');
select is(pg_temp.f(pg_temp.book(4, 1203, 705, 202), 'state'), 'booked', 'the desk books Camille');
select is(pg_temp.left_on(202), 8, 'with her pass, tried first');

-- ── who may leave a place open at the door ──
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(207), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Rita'),
  (pg_temp.u(208), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Saul');
do $$ begin perform pg_temp.give_pass(207); perform pg_temp.give_pass(208); end $$;
select is(pg_temp.assistant(4, 1250, 701, 203), 'conflict nothing_to_take', 'an assistant is refused for somebody without a pass, and says why');
select is(pg_temp.b(701, 203), null, 'no place is left behind');
select is(pg_temp.open_of(701), '2 4000', 'nor an open amount');
select is(pg_temp.assistant(4, 1251, 701, 207), 'completed', 'with a pass that covers the class it goes through');
select is(pg_temp.left_on(207) || ' ' || pg_temp.open_of(701), '9 2 4000', 'and the pass paid');
select is(pg_temp.walk(4, 1252, 701, 204), 'ERR DKO03 nothing_to_take', 'somebody of the staff who walks in themselves needs a pass');
select is(pg_temp.b(701, 204), null, 'and has no place without one');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "checkInSessions"]}' where id = pg_temp.u(101);
select is(pg_temp.book(4, 1253, 705, 205), 'ERR DKO08 not_allowed', 'a practitioner who books for nobody else');
select is(pg_temp.f(pg_temp.walk(4, 1254, 701, null, 'A client'), 'state'), 'attended', 'still lets a client in at the door');
select is(pg_temp.open_of(701), '3 6000', 'and the place is open');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "checkInSessions", "manageReservations"]}'
 where id = pg_temp.u(101);

-- ── what owes nothing ──
select is(pg_temp.f(pg_temp.cancel(3, 1210, pg_temp.b(705, 203)), 'late'), 'false', 'Nora cancels in time');
select is(pg_temp.open_of(705), '0 0', 'and owes nothing');
do $$ begin perform pg_temp.book(4, 1211, 706, 203); end $$;
select is(pg_temp.f(pg_temp.settle(1, 1212, pg_temp.b(706, 203), 'invoice'), 'paid_by.kind'), 'invoice', 'a place invoiced ahead');
select set_config('t.credits', pg_temp.credits(), false);
do $$ begin perform pg_temp.cancel(3, 1213, pg_temp.b(706, 203)); end $$;
select is(current_setting('t.credits') || ' then ' || pg_temp.credits(), '1 -2000 then 2 -4000', 'is credited whole when it is cancelled in time');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(702), pg_temp.u(203), 'attended'),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(703), pg_temp.u(205), 'attended');
select is(pg_temp.open_of(702), '0 0', 'a place booked before the class had a price stays free');
select is(pg_temp.settle(1, 1220, pg_temp.u(801), 'invoice'), 'ERR DKO14 nothing_open', 'and is never charged');
select is(pg_temp.open_of(703), '1 6000', 'an attended appointment owes its price, as a class does');

-- ── a no-show costs what the rules say ──
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values
  (pg_temp.u(101), pg_temp.u(301), 91, '{"no_show_cost": "nothing"}'), (pg_temp.u(101), pg_temp.u(301), 92, '{"no_show_cost": "credit"}');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version) values
  (pg_temp.u(803), pg_temp.u(101), pg_temp.u(708), pg_temp.u(203), 'booked', 91),
  (pg_temp.u(804), pg_temp.u(101), pg_temp.u(708), pg_temp.u(205), 'booked', 92);
do $$ begin perform public.session_attendance_close_tick(); end $$;
select is(pg_temp.place(1, 708, pg_temp.u(803)) ->> 'open_minor', null, 'a no-show that costs nothing owes nothing');
select is(pg_temp.place(1, 708, pg_temp.u(804)) ->> 'open_minor', '2000', 'one that costs a class owes it');
insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units, state, given_back_at)
select pg_temp.u(101), e.id, pg_temp.u(804), public.workspace_today(pg_temp.u(101)), 1, 'given_back', now() from public.session_entitlements e
 where e.member_id = pg_temp.u(202) and e.unit = 'session';
select is(pg_temp.place(1, 708, pg_temp.u(804)) ->> 'open_minor', null, 'a class given back is owed no more');

-- ── a business without passes ──
do $$ begin perform pg_temp.features('{"sessionPasses": false}'); end $$;
select is(pg_temp.book(3, 1300, 707, 203), 'ERR DKO08 payment_needed', 'with the passes off a person is refused online as before');
select is(pg_temp.assistant(4, 1310, 701, 203), 'conflict payment_needed', 'an assistant is refused at the door');
select is(pg_temp.assistant(4, 1311, 701, 208) || ' ' || pg_temp.left_on(208), 'conflict payment_needed 10',
          'also for somebody whose pass counts no more');
select is(pg_temp.walk(4, 1312, 701, 204), 'ERR DKO08 payment_needed', 'and so is somebody of the staff for themselves');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "checkInSessions"]}' where id = pg_temp.u(101);
select is(pg_temp.f(pg_temp.walk(4, 1313, 701, null, 'Another client'), 'state'), 'attended', 'the practitioner lets a client in');
update public.workspaces set role_permissions = role_permissions || '{"admin": ["viewRoster", "checkInSessions", "manageReservations"]}'
 where id = pg_temp.u(101);
select is(pg_temp.f(pg_temp.book(4, 1301, 707, 203), 'state'), 'booked', 'the desk books them');
select is(pg_temp.f(pg_temp.walk(4, 1302, 701, 205), 'state'), 'attended', 'the door lets them in');
select is(pg_temp.open_of(707), '1 2000', 'the place booked is open');
select is(pg_temp.place(1, 701, pg_temp.b(701, 205)) ->> 'open_minor', '2000', 'and so is the one at the door');
select is(pg_temp.settle(1, 1303, pg_temp.b(707, 203), 'pass'), 'ERR DKN01', 'no pass settles it');
select is(pg_temp.f(pg_temp.settle(1, 1304, pg_temp.b(707, 203), 'invoice'), 'paid_by.kind'), 'invoice', 'an invoice does');
do $$ begin perform pg_temp.features('{"sessionPasses": true}'); end $$;

-- ── a purchase that still runs ──
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(805), pg_temp.u(101), pg_temp.u(704), pg_temp.u(205), 'booked');
insert into public.session_place_purchases (workspace_id, session_id, booking_id, entitlement_id, invoice_id, request_id, amount_minor,
                                            currency, hold_until)
select pg_temp.u(101), pg_temp.u(704), pg_temp.u(805), e.id, pg_temp.f(current_setting('t.i2'), 'paid_by.invoice_id')::uuid,
       pg_temp.u(1400), 16000, 'EUR', now() + interval '1 hour' from public.session_entitlements e
 where e.member_id = pg_temp.u(202) and e.unit = 'session';
select is(pg_temp.settle(1, 1401, pg_temp.u(805), 'invoice'), 'ERR DKO14 purchase_running', 'a place being paid online is not charged at the desk');
select is(pg_temp.open_of(704), '0 0', 'and is not open meanwhile');

-- ── the minimum number of people ──
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'sessions.min_participants', '2'::jsonb);
insert into public.session_bookings (workspace_id, session_id, member_id, state, checked_in_at, checked_in_via) values
  (pg_temp.u(101), pg_temp.u(704), pg_temp.u(203), 'attended', now(), 'roster');
do $$ begin perform public.session_offers_tick(); end $$;
select is((select state from public.sessions where id = pg_temp.u(704)), 'scheduled',
          'one booked and one checked in are the two people the class needs: it is not called off');
delete from public.session_bookings where session_id = pg_temp.u(704) and member_id = pg_temp.u(203);
do $$ begin perform public.session_offers_tick(); end $$;
select is((select state || ' ' || state_reason from public.sessions where id = pg_temp.u(704)), 'cancelled below_minimum',
          'with one alone it is');

select * from finish();
rollback;
