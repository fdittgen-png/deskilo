-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the classes earned, through the commands a person uses: a place moved, a course, an appointment with its deposit, a
-- pass sold, credited and voided, and a sale that cannot be shared. After every step the shares of a sale and what is left
-- of it make its invoice less its credit notes, and nothing is left below zero.
--
-- Worked out by hand.
--   A course of four evenings at 90.00: 22.50 each. Its first evening called off: 22.50 come back and are not used; 30.00
--   credited take those first, and 7.50 from the last evening.
--   A massage at 60.00 with a deposit of a quarter: 15.00, then 45.00.
--   A pass of three at 100.00: 33.33, 33.33; 50.00 credited: 33.34 out of what is left, 16.66 back from the newest use.
begin;
select plan(44);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009951' || lpad(n::text, 4, '0'))::uuid $$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end $f$;
-- a command with the business and a request id before what it is asked
create function pg_temp.ask(n int, p_command text, p_req int, variadic p_with text[]) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.%I(%L, %L, %s)::text', p_command, pg_temp.u(101), pg_temp.u(p_req),
    (select string_agg(coalesce(quote_literal(x), 'null'), ', ' order by o) from unnest(p_with) with ordinality w(x, o)))) $f$;
-- the live place of person [n] in a class, and the place as it was before it was moved or cancelled
create function pg_temp.at(p_session uuid, n int) returns uuid language sql stable as $f$
  select id from public.session_bookings where session_id = p_session and member_id = pg_temp.u(200 + n)
   order by (state <> 'cancelled') desc, created_datetime desc limit 1 $f$;
create function pg_temp.evening(n int) returns uuid language sql stable as $f$
  select id from public.sessions where course_series_id is not null and workspace_id = pg_temp.u(101) order by starts_at offset n - 1 limit 1 $f$;
-- a class, and an appointment of person [n], by name for the assertions
create function pg_temp.put(k text, v text) returns void language sql as $f$ select set_config('t.' || k, coalesce(v, ''), false) $f$;
create function pg_temp.got(k text) returns uuid language sql stable as $f$ select nullif(current_setting('t.' || k, true), '')::uuid $f$;
-- the shares of an invoice: each with its kind and amount, in the order they were written
create function pg_temp.shares(p_invoice uuid) returns text language sql stable as $f$
  select coalesce(string_agg(a.kind || ' ' || a.amount_minor, ', ' order by a.ord), 'none') from public.session_sale_allocations a where a.invoice_id = p_invoice $f$;
-- what a class took of an invoice
create function pg_temp.worth(p_invoice uuid, p_session uuid) returns bigint language sql stable as $f$
  select coalesce(sum(a.amount_minor), 0)::bigint from public.session_sale_allocations a where a.invoice_id = p_invoice and a.session_id = p_session $f$;
create function pg_temp.rest(p_invoice uuid) returns bigint language sql stable as $f$
  select s.left_minor from (select (select e.id from public.session_entitlements e where e.source_invoice_id = p_invoice) as pass) x
   cross join lateral public.session_sale_state(pg_temp.u(101), x.pass, p_invoice) s $f$;
-- the shares and what is left make the documents, and nothing is left below zero
create function pg_temp.adds_up(p_invoice uuid, p_step text) returns text language sql as $f$
  select is((select sum(a.amount_minor) from public.session_sale_allocations a where a.invoice_id = p_invoice) + greatest(pg_temp.rest(p_invoice), 0),
            (select coalesce(sum(i.total_cents) filter (where i.voided_at is null), 0) from public.invoices i where p_invoice in (i.id, i.credit_of_invoice_id))::numeric, 'it adds up: ' || p_step) $f$;
create function pg_temp.credit(p_req int, p_invoice uuid, p_minor int) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), p_invoice, pg_temp.u(p_req),
    jsonb_build_array(jsonb_build_object('line_id', (select i.lines #>> '{0,commercial,line_id}' from public.invoices i where i.id = p_invoice),
                                         'quantity', trim_scale(round(p_minor::numeric / (select i.total_cents from public.invoices i where i.id = p_invoice), 6))::text)))), 'invoice_id') $f$;
create function pg_temp.pay(p_invoice uuid) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  select i.workspace_id, i.id, i.total_cents, 'exact', 'confirmed' from public.invoices i where i.id = p_invoice $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 to 8 customers
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'money995-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 8) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Shares', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "configurableSettings": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 8) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id in (select pg_temp.u(n) from generate_series(1, 8) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery, session_opens_days,
                             session_buffer_after_minutes, session_step_minutes, session_deposit_percent, room_kind) values
  (pg_temp.u(301), pg_temp.u(101), 'Vinyasa', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site', 60, null, null, null, null),
  (pg_temp.u(303), pg_temp.u(101), 'Yoga course', 9000, pg_temp.u(601), 50, 'course', 12, 'on_site', 60, null, null, null, null),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'on_site', null, 15, 30, 25, 'treatment');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Cabin', 'treatment', 1);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(303)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(502), d, null, '09:00', '18:00', true from generate_series(1, 7) d;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Three classes', 3, 180, '{}', 10000, 'EUR');
-- 701 to 706: classes at 20.00 on the days to come, whatever the hour is now: the course below has the same room at 05.00; 707 costs nothing
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state, offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), d.at, d.at + interval '1 hour', 12, 'single', 'scheduled',
       case when n < 7 then 2000 end, case when n < 7 then 'EUR' end
  from generate_series(1, 7) n cross join lateral (select ((now() at time zone 'Europe/Paris')::date + 3 + n + time '20:00') at time zone 'Europe/Paris' as at) d;

-- ── a place with an invoice of its own, moved by the desk ──
do $$ declare v text; begin
  v := pg_temp.ask(1, 'book_session_once', 1001, pg_temp.u(701)::text, pg_temp.u(202)::text);
  perform pg_temp.put('place', pg_temp.ask(1, 'session_place_settle_v1', 1002, pg_temp.at(pg_temp.u(701), 2)::text, 'invoice')::jsonb #>> '{paid_by,invoice_id}');
end $$;
select is(pg_temp.shares(pg_temp.got('place')), 'use 2000', 'a place on an invoice of its own takes all of it');
select matches(pg_temp.ask(1, 'session_move_booking_v1', 1003, pg_temp.at(pg_temp.u(701), 2)::text, pg_temp.u(702)::text), 'moved_from', 'the desk moves it to another date');
select is(pg_temp.shares(pg_temp.got('place')), 'use 2000, refund -2000', 'its invoice is credited, and the class it left keeps nothing');
select is(public.session_worth_open(pg_temp.u(702)), '{to_pay}', 'the class it is in now waits for an invoice of its own');
do $$ begin
  perform pg_temp.put('place2', pg_temp.ask(1, 'session_place_settle_v1', 1004, pg_temp.at(pg_temp.u(702), 2)::text, 'invoice')::jsonb #>> '{paid_by,invoice_id}');
end $$;
select is(pg_temp.worth(pg_temp.got('place2'), pg_temp.u(702)) || ' ' || pg_temp.worth(pg_temp.got('place'), pg_temp.u(701)), '2000 0', 'and is worth it once it is written');
select is(public.session_worth_open(pg_temp.u(702)), '{}', 'then nothing is open there');

-- ── a pass: a longer story, and the sums after every step ──
do $$ declare v text; begin
  v := pg_temp.ask(1, 'session_entitlement_sell_v1', 1010, pg_temp.u(203)::text, pg_temp.u(901)::text, 'settled', null);
  perform pg_temp.put('sold', v);
  perform pg_temp.put('pass', pg_temp.f(v, 'invoice_id'));
  perform pg_temp.pay(pg_temp.got('pass'));
  v := pg_temp.ask(3, 'book_session_once', 1011, pg_temp.u(701)::text, pg_temp.u(203)::text);
end $$;
select pg_temp.adds_up(pg_temp.got('pass'), 'sold and used once');
select is(pg_temp.shares(pg_temp.got('pass')), 'use 3333', 'a third of 100.00');
do $$ begin perform pg_temp.ask(3, 'session_move_booking_v1', 1012, pg_temp.at(pg_temp.u(701), 3)::text, pg_temp.u(703)::text); end $$;
select is(pg_temp.shares(pg_temp.got('pass')), 'use 3333, given_back -3333, use 3333', 'moved by the person, the share comes back and is taken again');
select is(pg_temp.worth(pg_temp.got('pass'), pg_temp.u(701)) || ' ' || pg_temp.worth(pg_temp.got('pass'), pg_temp.u(703)), '0 3333', 'by the class they are in now');
select pg_temp.adds_up(pg_temp.got('pass'), 'moved');
do $$ begin perform pg_temp.ask(3, 'book_session_once', 1013, pg_temp.u(704)::text, pg_temp.u(203)::text); end $$;
select pg_temp.adds_up(pg_temp.got('pass'), 'used twice');
select pg_temp.put('note', pg_temp.credit(1014, pg_temp.got('pass'), 5000));
select is(pg_temp.worth(pg_temp.got('pass'), pg_temp.u(703)) || ' ' || pg_temp.worth(pg_temp.got('pass'), pg_temp.u(704)) || ' ' || pg_temp.rest(pg_temp.got('pass')),
          '3333 1667 0', '50.00 credited: what is left first, then the newest use');
select pg_temp.adds_up(pg_temp.got('pass'), 'credited in part');
select is(pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.got('note'))), '', 'the credit note was a mistake');
select is(pg_temp.worth(pg_temp.got('pass'), pg_temp.u(703)) || ' ' || pg_temp.worth(pg_temp.got('pass'), pg_temp.u(704)) || ' ' || pg_temp.rest(pg_temp.got('pass')),
          '3333 3333 3334', 'and the use has its share again');
select pg_temp.adds_up(pg_temp.got('pass'), 'the credit note voided');
do $$ begin perform pg_temp.ask(3, 'cancel_session_booking', 1015, pg_temp.at(pg_temp.u(704), 3)::text); end $$;
select is(pg_temp.worth(pg_temp.got('pass'), pg_temp.u(704)), 0::bigint, 'given back before the class, nothing of it stays there');
select pg_temp.adds_up(pg_temp.got('pass'), 'given back');
do $$ begin perform pg_temp.ask(3, 'book_session_once', 1016, pg_temp.u(705)::text, pg_temp.u(203)::text); end $$;
select pg_temp.adds_up(pg_temp.got('pass'), 'used again');
do $$ begin delete from public.invoice_matches where invoice_id = pg_temp.got('pass'); end $$;
select is(pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.got('pass'))), '', 'the invoice itself was a mistake');
select is((select sum(a.amount_minor) from public.session_sale_allocations a where a.invoice_id = pg_temp.got('pass')), 0::numeric, 'no class keeps a share of it');
select pg_temp.adds_up(pg_temp.got('pass'), 'voided');

-- ── working out an amount never refuses a command ──
do $$ declare v text; begin
  v := pg_temp.ask(1, 'session_entitlement_sell_v1', 1020, pg_temp.u(204)::text, pg_temp.u(901)::text, 'settled', null);
  perform pg_temp.put('pass4', pg_temp.f(v, 'invoice_id'));
  perform pg_temp.pay(pg_temp.got('pass4'));
  v := pg_temp.ask(4, 'book_session_once', 1021, pg_temp.u(701)::text, pg_temp.u(204)::text);
end $$;
create function pg_temp.broken() returns trigger language plpgsql as $f$ begin
  if new.amount_minor <> 0 then raise exception 'no amount today'; end if; return new; end $f$;
create trigger broken before insert on public.session_sale_allocations for each row execute function pg_temp.broken();
select matches(pg_temp.ask(4, 'cancel_session_booking', 1022, pg_temp.at(pg_temp.u(701), 4)::text), '"cancelled"', 'a use is given back although its counter-row cannot be written');
select is((select a.kind || ' ' || a.amount_minor || ' ' || a.basis from public.session_sale_allocations a where a.invoice_id = pg_temp.got('pass4') order by a.ord desc limit 1),
          'given_back 0 open', 'and it stands open');
drop trigger broken on public.session_sale_allocations;

-- ── a course ──
-- it begins after the last of the classes above: they stand at the hour the test runs, in the same room with the same teacher
do $$ declare v text; begin
  v := pg_temp.run_as(1, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101), (select jsonb_build_object('service_id', pg_temp.u(303),
    'practitioner_id', pg_temp.u(501), 'room_id', pg_temp.u(401), 'weekday', extract(isodow from d.day)::int, 'starts_local', '05:00', 'duration_minutes', 50,
    'capacity', 12, 'valid_from', d.day, 'course', '{"title": "Beginners", "occurrences": 4}'::jsonb) from (select (now() at time zone 'Europe/Paris')::date + 11 as day) d)));
  v := pg_temp.ask(1, 'session_course_book_v1', 1030, (select c.id::text from public.session_course_series c where c.workspace_id = pg_temp.u(101)), pg_temp.u(205)::text);
  perform pg_temp.put('course', pg_temp.ask(1, 'session_place_settle_v1', 1031, pg_temp.at(pg_temp.evening(2), 5)::text, 'invoice')::jsonb #>> '{paid_by,invoice_id}');
end $$;
select is(pg_temp.shares(pg_temp.got('course')), 'use 2250, use 2250, use 2250, use 2250', 'a course of four evenings at 90.00');
do $$ begin perform pg_temp.ask(5, 'cancel_session_booking', 1032, pg_temp.at(pg_temp.evening(3), 5)::text); end $$;
select is(pg_temp.worth(pg_temp.got('course'), pg_temp.evening(3)), 2250::bigint, 'who stays away from one evening pays for it all the same');
do $$ declare s public.sessions; begin
  select * into s from public.sessions where id = pg_temp.evening(1);
  update public.sessions set state = 'cancelled', state_reason = 'called off' where id = s.id;
  perform public.session_booked_call_off(s);
end $$;
select is(pg_temp.worth(pg_temp.got('course'), pg_temp.evening(1)) || ' ' || pg_temp.rest(pg_temp.got('course')), '0 2250',
          'an evening the business calls off is worth nothing: its share is not used');
select pg_temp.put('note2', pg_temp.credit(1033, pg_temp.got('course'), 3000));
select is(pg_temp.worth(pg_temp.got('course'), pg_temp.evening(4)) || ' ' || pg_temp.rest(pg_temp.got('course')), '1500 0', '30.00 credited take that first, then the last evening');
select pg_temp.adds_up(pg_temp.got('course'), 'the course credited in part');
select pg_temp.put('note3', pg_temp.credit(1034, pg_temp.got('course'), 6000));
select is((select sum(a.amount_minor) from public.session_sale_allocations a where a.invoice_id = pg_temp.got('course')), 0::numeric, 'credited whole, no evening keeps anything');
select pg_temp.adds_up(pg_temp.got('course'), 'the course credited whole');

-- ── an appointment: its deposit, moved, its rest ──
create function pg_temp.hour(p_day int, p_hour int) returns timestamptz language sql stable as $f$
  select ((now() at time zone 'Europe/Paris')::date + p_day + make_time(p_hour, 0, 0)) at time zone 'Europe/Paris' $f$;
create function pg_temp.massage(p_req int, n int, p_day int) returns void language plpgsql as $f$
declare v text; begin
  v := pg_temp.ask(n, 'book_appointment_once', p_req, pg_temp.u(302)::text, pg_temp.u(502)::text, pg_temp.hour(p_day, 10)::text, pg_temp.u(200 + n)::text);
  perform pg_temp.put('b' || n, pg_temp.f(v, 'booking_id'));
  perform pg_temp.put('dep' || n, (select d.invoice_id::text from public.session_deposits d where d.booking_id = pg_temp.got('b' || n)));
  perform pg_temp.pay(pg_temp.got('dep' || n));
end $f$;
create function pg_temp.of(p_booking uuid) returns uuid language sql stable as $f$ select session_id from public.session_bookings where id = p_booking $f$;
do $$ begin
  perform pg_temp.massage(1040, 6, 5);
  perform pg_temp.put('old6', pg_temp.of(pg_temp.got('b6'))::text);
  perform pg_temp.put('b6', pg_temp.f(pg_temp.ask(6, 'reschedule_appointment_once', 1041, pg_temp.got('b6')::text, pg_temp.u(502)::text, pg_temp.hour(6, 15)::text), 'booking_id'));
end $$;
select is(pg_temp.worth(pg_temp.got('dep6'), pg_temp.got('old6')) || ' ' || pg_temp.worth(pg_temp.got('dep6'), pg_temp.of(pg_temp.got('b6'))), '0 1500',
          'an appointment moved takes its deposit to the new time');
select is(pg_temp.shares(pg_temp.got('dep6')), 'use 1500, moved -1500, moved 1500', 'by a counter-row and a new one');
select pg_temp.adds_up(pg_temp.got('dep6'), 'the appointment moved');
select is(public.session_worth_open(pg_temp.of(pg_temp.got('b6'))), '{not_invoiced}', 'its rest is not invoiced yet');
do $$ begin
  update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_via = 'roster' where id = pg_temp.got('b6');
  update public.sessions set state = 'completed' where id = pg_temp.of(pg_temp.got('b6'));
  perform pg_temp.put('rest6', (select d.remainder_invoice_id::text from public.session_deposits d where d.booking_id = pg_temp.got('b6')));
end $$;
select is(pg_temp.worth(pg_temp.got('dep6'), pg_temp.of(pg_temp.got('b6'))) + pg_temp.worth(pg_temp.got('rest6'), pg_temp.of(pg_temp.got('b6'))), 6000::bigint,
          'the deposit and the rest make the price');
select is(public.session_worth_open(pg_temp.of(pg_temp.got('b6'))), '{}', 'and nothing is open');
-- cancelled late, the deposit kept as invoiced
do $$ begin
  perform pg_temp.massage(1050, 7, 7);
  perform pg_temp.run_as(1, format('select public.set_setting(%L, ''sessions.kept_deposit_treatment'', ''"kept_invoiced"''::jsonb, '''')::text', pg_temp.u(101)));
  update public.session_bookings set cancel_deadline = now() - interval '1 minute' where id = pg_temp.got('b7');
  perform pg_temp.put('r7', pg_temp.ask(7, 'cancel_session_booking', 1051, pg_temp.got('b7')::text));
end $$;
select is((select d.outcome || ' ' || pg_temp.worth(d.invoice_id, d.session_id) || ' ' || pg_temp.rest(d.invoice_id) from public.session_deposits d where d.booking_id = pg_temp.got('b7')),
          'kept_invoiced 1500 0', 'a deposit kept stays with the appointment that did not take place: no class is worth it, and nothing of it is left to use');
-- cancelled in time, the deposit credited
do $$ begin
  perform pg_temp.massage(1060, 8, 8);
  perform pg_temp.ask(8, 'cancel_session_booking', 1061, pg_temp.got('b8')::text);
end $$;
select is(pg_temp.shares(pg_temp.got('dep8')), 'use 1500, refund -1500', 'a deposit credited leaves the appointment nothing');
select pg_temp.adds_up(pg_temp.got('dep8'), 'the deposit credited');

-- ── two places on one invoice: no command writes it, and it is not passed over ──
do $$ begin
  perform pg_temp.ask(1, 'book_session_once', 1070, pg_temp.u(706)::text, pg_temp.u(202)::text);
  perform pg_temp.ask(1, 'book_session_once', 1071, pg_temp.u(706)::text, pg_temp.u(206)::text);
  perform pg_temp.put('two', pg_temp.ask(1, 'session_place_settle_v1', 1072, pg_temp.at(pg_temp.u(706), 2)::text, 'invoice')::jsonb #>> '{paid_by,invoice_id}');
  update public.session_bookings set paid_kind = 'invoice', paid_ref = pg_temp.got('two') where id = pg_temp.at(pg_temp.u(706), 6);
end $$;
select is((select string_agg(a.basis || ' ' || a.amount_minor, ', ' order by a.ord) from public.session_sale_allocations a where a.invoice_id = pg_temp.got('two')),
          'sale 2000, open 0', 'a second place on an invoice stands open');
select is(public.session_worth_open(pg_temp.u(706)), '{unreadable}', 'and the class says so');

-- ── a place that costs nothing ──
do $$ begin perform pg_temp.ask(1, 'book_session_once', 1080, pg_temp.u(707)::text, pg_temp.u(202)::text); end $$;
select is(public.session_worth_open(pg_temp.u(707)), '{}', 'a place given freely is worth 0 and complete');

select * from finish();
rollback;
