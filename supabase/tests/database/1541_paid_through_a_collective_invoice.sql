-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- What is paid through a collective invoice counts as paid: a pass is valid, an appointment with a deposit is confirmed, a bought place
-- in a class is booked; the payment taken back, the rest given up and a hold that ran out before do to each what they do to an invoice
-- paid alone, which stands beside every case here. A part payment does nothing. Rolled back.
begin;
select plan(55);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00577200' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the statement's text, or the refusal's state and detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || ' ' || sqlerrm || ' ' || coalesce(d, '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(nullif(v, ''), 'ok');
end $f$;
-- a step of the fixture that was refused stops the file with its reason
create function pg_temp.must(p_answer text) returns text language plpgsql as $f$
begin
  if p_answer like 'ERR%' then raise exception 'the fixture was refused: %', p_answer; end if;
  return p_answer;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 to 13 customers
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'together-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 13) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Ensemble', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "invoiceSettlement": true, "onlinePayments": true, "billingCustomers": true,
     "services": true, "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionNotices": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 13) n;
update public.profiles set display_name = 'Person', street = '1 rue X', postal_code = '75001', city = 'Paris', country_code = 'FR'
 where id in (select pg_temp.u(n) from generate_series(1, 13) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity,
                             room_kind, delivery, session_deposit_percent) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, null, 'online', 25),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 1500, pg_temp.u(601), 60, 'class', 12, null, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name)
select pg_temp.u(500 + n), pg_temp.u(101), 'Teacher ' || n from generate_series(1, 13) n;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(500 + n), pg_temp.u(301) from generate_series(2, 13) n
union all select pg_temp.u(101), pg_temp.u(501), pg_temp.u(302);
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(500 + n), extract(isodow from (now() at time zone 'Europe/Paris')::date + 3)::int, null, '09:00', '13:00', true
  from generate_series(2, 13) n;
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(401), date_trunc('hour', now()) + interval '3 days',
        date_trunc('hour', now()) + interval '3 days 1 hour', 12, 'single', 'scheduled', 1500, 'EUR');
insert into public.class_listings (workspace_id, session_id, practitioner_id, service_id, audience)
values (pg_temp.u(101), pg_temp.u(701), pg_temp.u(501), pg_temp.u(302), 'members');
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Cinq cours', 5, 60, 6000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'session_pass', 'Un cours', 1, 30, 1500, 'EUR');

-- person n buys a pass at 60.00, an appointment with a deposit of 15.00 and a place in a class at 15.00: three invoices, 90.00
create function pg_temp.buys(n int) returns void language plpgsql as $f$
begin
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text',
    pg_temp.u(101), pg_temp.u(1000 + n), pg_temp.u(200 + n), pg_temp.u(901), 'settled')));
  perform pg_temp.must(pg_temp.run_as(n, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(1100 + n), pg_temp.u(301), pg_temp.u(500 + n),
    ((now() at time zone 'Europe/Paris')::date + 3 + time '10:00') at time zone 'Europe/Paris', pg_temp.u(200 + n))));
  perform pg_temp.must(pg_temp.run_as(n, format('select public.class_buy_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(1200 + n), pg_temp.u(701), pg_temp.u(902))));
end $f$;
create function pg_temp.dep(n int) returns public.session_deposits language sql as $f$
  select d.* from public.session_deposits d join public.session_bookings b on b.id = d.booking_id where b.member_id = pg_temp.u(200 + n)
$f$;
create function pg_temp.pp(n int) returns public.session_place_purchases language sql as $f$
  select d.* from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id where b.member_id = pg_temp.u(200 + n)
$f$;
create function pg_temp.pass(n int) returns public.session_entitlements language sql as $f$
  select e.* from public.session_entitlements e where e.member_id = pg_temp.u(200 + n) and e.product_id = pg_temp.u(901)
$f$;
create function pg_temp.invs(n int) returns uuid[] language sql as $f$
  select array[(pg_temp.pass(n)).source_invoice_id, (pg_temp.dep(n)).invoice_id, (pg_temp.pp(n)).invoice_id]
$f$;
-- where the three things of person n stand: pass | deposit, appointment, booking | bought place, booking | late money of the two
create function pg_temp.st(n int) returns text language sql as $f$
  select format('%s | %s %s %s | %s %s | %s %s', (pg_temp.pass(n)).state,
    d.state, (select s.state from public.sessions s where s.id = d.session_id), (select b.state from public.session_bookings b where b.id = d.booking_id),
    p.state, (select b.state from public.session_bookings b where b.id = p.booking_id), coalesce(d.late_minor, 0), coalesce(p.late_minor, 0))
    from pg_temp.dep(n) d, pg_temp.pp(n) p
$f$;
-- the invoices of person n in one collective invoice: its id
create function pg_temp.gather(n int, p_ids uuid[]) returns uuid language sql as $f$
  select pg_temp.must(pg_temp.run_as(1, format('select public.settle_invoices(%L, %L, %L::uuid[])::text', pg_temp.u(101), pg_temp.u(200 + n), p_ids)))::uuid
$f$;
-- money of person n came in on p_day and is matched with the invoice, as a person does it
create function pg_temp.pay(n int, p_inv uuid, p_cents int, p_resolution text default 'exact', p_day date default null) returns text language plpgsql as $f$
declare v uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode, occurred_on)
  values (pg_temp.u(101), pg_temp.u(200 + n), 'credit', 'payment', p_cents, 'Transfer', to_char(public.workspace_today(pg_temp.u(101)), 'YYYY-MM'), 'explicit',
          coalesce(p_day, public.workspace_today(pg_temp.u(101)))) returning id into v;
  return pg_temp.must(pg_temp.run_as(1, format('select public.match_invoice(%L, %L, %L, %L, %s)::text', p_inv, v, p_resolution, 'a note', p_cents)));
end $f$;
-- the payment is taken back: what the server deletes when a match is undone
create function pg_temp.back(p_invs uuid[]) returns void language sql as $f$
  delete from public.invoice_match_payments where invoice_id = any (p_invs);
  delete from public.invoice_matches where invoice_id = any (p_invs);
$f$;
-- the two holds of person n ended a minute ago, and the runs of the minute saw it
create function pg_temp.lapse(n int) returns void language plpgsql as $f$
begin
  update public.sessions set hold_until = now() - interval '1 minute' where id = (pg_temp.dep(n)).session_id;
  update public.session_deposits set hold_until = now() - interval '1 minute' where id = (pg_temp.dep(n)).id;
  update public.session_bookings set held_until = now() - interval '1 minute' where id = (pg_temp.pp(n)).booking_id;
  update public.session_place_purchases set hold_until = now() - interval '1 minute' where id = (pg_temp.pp(n)).id;
  perform public.session_deposit_holds_tick();
  perform public.session_place_purchase_holds_tick();
end $f$;

-- what the account of person n says: owed, and to be paid back
create function pg_temp.account(n int) returns text language sql as $f$
  select (a ->> 'open_total_cents') || ' ' || (a ->> 'refunds_due_cents')
    from (select pg_temp.must(pg_temp.run_as(1, format('select public.member_account(%L)::text', pg_temp.u(200 + n))))::jsonb as a) x
$f$;

-- ── 1: person 2 pays one collective invoice, person 3 pays the three alone ──
do $s$ begin
  perform pg_temp.buys(2); perform pg_temp.buys(3);
  perform set_config('t.c2', pg_temp.gather(2, pg_temp.invs(2))::text, false);
end $s$;
select is(pg_temp.st(2), 'pending | held held_for_payment held | held held | 0 0', 'taken into one invoice, nothing is paid yet');
select is(pg_temp.account(2), '9000 0', '... and the account asks for the 90.00 once');
do $s$ begin perform pg_temp.pay(2, current_setting('t.c2')::uuid, 7000, 'under_accepted'); end $s$;
select is(pg_temp.st(2), 'pending | held held_for_payment held | held held | 0 0', '70.00 of 90.00 change nothing, although they would pay any one of them');
select is(pg_temp.account(2), '2000 0', '... and the account asks for the 20.00 that are left');
do $s$ begin
  perform pg_temp.pay(2, current_setting('t.c2')::uuid, 2000);
  perform pg_temp.pay(3, x, (select total_cents from public.invoices where id = x)) from unnest(pg_temp.invs(3)) x;
end $s$;
select is(pg_temp.st(2), 'active | paid scheduled booked | paid booked | 0 0', 'the rest is paid: the pass is valid, the appointment confirmed, the place booked');
select is(pg_temp.account(2) || ' | ' || pg_temp.account(3), '0 0 | 0 0', '... and nothing is owed any more, as for whoever paid each alone');
select is(pg_temp.st(2), pg_temp.st(3), '... as for whoever paid each alone');
select is((pg_temp.pass(2)).valid_until, (pg_temp.pass(3)).valid_until, '... and the pass is valid as long');
do $s$ begin perform pg_temp.back(array[current_setting('t.c2')::uuid]); perform pg_temp.back(pg_temp.invs(3)); end $s$;
select is(pg_temp.st(2), 'pending | paid scheduled booked | paid booked | 0 0', 'the payment is taken back: the unused pass waits again, what was confirmed stays');
select is(pg_temp.st(2), pg_temp.st(3), '... as for whoever paid each alone');

-- ── 2: the rest is given up ──────────────────────────────────────────────
do $s$ begin
  perform pg_temp.buys(4); perform pg_temp.buys(5);
  perform set_config('t.c4', pg_temp.gather(4, pg_temp.invs(4))::text, false);
  perform pg_temp.pay(4, current_setting('t.c4')::uuid, 5000, 'under_accepted');
  perform pg_temp.pay(5, x, 500, 'under_accepted') from unnest(pg_temp.invs(5)) x;
  update public.invoice_matches set writeoff_at = now() where invoice_id = current_setting('t.c4')::uuid or invoice_id = any (pg_temp.invs(5));
end $s$;
select is(pg_temp.st(4), 'active | held held_for_payment held | paid booked | 0 0', 'the rest is given up: the pass and the place count, the appointment waits');
select is(pg_temp.st(4), pg_temp.st(5), '... as for an invoice alone');

-- ── 3: the holds ran out before the money came ───────────────────────────
do $s$ begin
  perform pg_temp.buys(6); perform pg_temp.buys(7);
  perform set_config('t.c6', pg_temp.gather(6, pg_temp.invs(6))::text, false);
  perform pg_temp.lapse(6); perform pg_temp.lapse(7);
end $s$;
select is(pg_temp.st(6), 'pending | lapsed expired cancelled | lapsed cancelled | 0 0', 'the holds ended, nothing was paid');
select is(pg_temp.st(6), pg_temp.st(7), '... as for invoices alone');
do $s$ begin perform pg_temp.pay(6, current_setting('t.c6')::uuid, 8000, 'under_accepted'); end $s$;
select is(pg_temp.st(6), 'pending | lapsed expired cancelled | lapsed cancelled | 0 0', 'a part of the collective invoice is late money of nobody');
do $s$ begin
  perform pg_temp.pay(6, current_setting('t.c6')::uuid, 1000);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  select pg_temp.u(101), i.id, i.total_cents, 'exact', 'confirmed' from public.invoices i where i.id = any (pg_temp.invs(7));
end $s$;
select is(pg_temp.st(6), 'active | lapsed expired cancelled | lapsed cancelled | 1500 1500', 'paid whole: each is late money with its own total, the pass is valid');
select is(pg_temp.st(6), pg_temp.st(7), '... as for invoices alone');
do $s$ begin
  update public.invoice_matches set note = 'read again' where invoice_id = current_setting('t.c6')::uuid;
  update public.invoice_matches set note = 'and again' where invoice_id = current_setting('t.c6')::uuid;
end $s$;
select is((select format('%s %s %s', d.late_minor, jsonb_array_length(d.late_sources), d.reconcile_state) from pg_temp.dep(6) d), '1500 1 open', 'however often the payment is touched it is there once');

-- what a person does with it: the credit note of the lapsed invoice is paid back, then the late money is told settled
select is(public.credit_note_refund_due_cents((pg_temp.dep(6)).credit_note_id), 1500::bigint, 'on the credit note of the appointment its 15.00 are to be paid back, never the 90.00');
select is(pg_temp.run_as(1, format('select public.settle_credit_invoice(%L, %L, 1500, %L, %L)::text', (pg_temp.dep(6)).credit_note_id, 'back', public.workspace_today(pg_temp.u(101)), 'transfer')),
  'ok', 'they are paid back');
select is(pg_temp.run_as(1, format('select public.settle_credit_invoice(%L, %L, 1500, null, %L)::text', (pg_temp.pp(6)).credit_note_id, 'kept', 'credit')),
  'ok', '... and those of the class are kept as a credit');
select is(pg_temp.run_as(1, format($q$select (public.session_deposit_reconcile_v1(%L, %L, 'refunded', 'transfer'))->>'state'$q$, pg_temp.u(101), (pg_temp.dep(6)).id)), 'refunded', 'the late money of the appointment is settled');
select is(pg_temp.run_as(1, format($q$select (public.session_deposit_reconcile_v1(%L, %L, 'kept_as_credit', ''))->>'state'$q$, pg_temp.u(101), (pg_temp.pp(6)).id)), 'kept_as_credit', '... that of the class too');
select is((select format('%s %s', m.paid_cents, s.state) from public.invoice_matches m, public.invoice_standing(m.invoice_id) s where m.invoice_id = current_setting('t.c6')::uuid),
  '9000 paid', 'the payment of the collective invoice is untouched');
do $s$ begin update public.invoice_matches set note = 'later' where invoice_id = current_setting('t.c6')::uuid; end $s$;
select is((pg_temp.dep(6)).reconcile_state || ' ' || (pg_temp.pp(6)).reconcile_state, 'refunded kept_as_credit', 'a later touch of the payment opens nothing that was settled');
do $s$ begin perform pg_temp.back(array[current_setting('t.c6')::uuid]); perform pg_temp.back(pg_temp.invs(7)); end $s$;
select is(pg_temp.st(6), 'pending | lapsed expired cancelled | lapsed cancelled | 0 0', 'the payment is taken back: no late money any more');
select is(pg_temp.st(6), pg_temp.st(7), '... as for invoices alone');

-- ── 4: a collective invoice inside another, as old records have it, and a customer joined into another ──
do $s$ begin
  perform pg_temp.buys(8);
  perform set_config('t.c8', pg_temp.gather(8, pg_temp.invs(8))::text, false);
  perform pg_temp.buys(9);
  perform set_config('t.c9', pg_temp.gather(9, pg_temp.invs(9))::text, false);
  update public.invoices set settled_by_invoice_id = current_setting('t.c9')::uuid where id = current_setting('t.c8')::uuid;
end $s$;
select is((select array_agg(x order by o) from public.invoices_collected_by(current_setting('t.c9')::uuid) with ordinality l(x, o)),
  (select array_agg(x order by x) from unnest(pg_temp.invs(8) || pg_temp.invs(9) || array[current_setting('t.c8')::uuid, current_setting('t.c9')::uuid]) x),
  'the outer one collects them all, listed in one order');
do $s$ begin perform pg_temp.pay(9, current_setting('t.c9')::uuid, 9000); end $s$;
select is(pg_temp.st(8), 'active | paid scheduled booked | paid booked | 0 0', 'the outer one is paid: what the inner one collected counts');
select is(pg_temp.st(9), 'active | paid scheduled booked | paid booked | 0 0', '... and what it collected itself');
do $s$ begin
  insert into public.members (id, workspace_id, status) values (pg_temp.u(220), pg_temp.u(101), 'active');
  insert into public.billing_parties (member_id, workspace_id, first_name, last_name, company, vat_id, country_code, street, city, postal_code)
  values (pg_temp.u(220), pg_temp.u(101), 'Sophie', 'Martin', '', '', 'FR', '1 rue X', 'Paris', '75001');
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1020 + g), pg_temp.u(220), pg_temp.u(901), 'settled')))
    from generate_series(1, 2) g;
  perform set_config('t.c20', pg_temp.gather(20, (select array_agg(e.source_invoice_id) from public.session_entitlements e where e.member_id = pg_temp.u(220) and e.source_invoice_id is not null))::text, false);
  -- a collective invoice is made for a member and a customer is what is joined: a record of both, as an import can leave it
  set local session_replication_role = replica;
  update public.members set status = 'customer' where id = pg_temp.u(220);
  set local session_replication_role = origin;
  perform pg_temp.must(pg_temp.run_as(1, format('select public.records_join_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(213), pg_temp.u(220),
    pg_temp.must(pg_temp.run_as(1, format('select public.records_join_preview_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(213), pg_temp.u(220))))::jsonb #>> '{one_stays,revision}', pg_temp.u(504))));
  perform pg_temp.pay(13, current_setting('t.c20')::uuid, 12000);
end $s$;
select is((select string_agg(e.state, ' ') from public.session_entitlements e join public.invoices i on i.id = e.source_invoice_id where i.settled_by_invoice_id = current_setting('t.c20')::uuid),
  'active active', 'of a customer joined into another the passes count once that one pays');

-- ── 5: a collective invoice that owes nothing, and one that is refused after money came ──
do $s$ declare v_note uuid; begin
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1031), pg_temp.u(210), pg_temp.u(901), 'settled')));
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1032), pg_temp.u(210), pg_temp.u(901), 'settled')));
  perform set_config('t.x', (select i.id::text from public.session_entitlements e join public.invoices i on i.id = e.source_invoice_id where e.member_id = pg_temp.u(210) order by i.number limit 1), false);
  perform set_config('t.y', (select e.source_invoice_id::text from public.session_entitlements e where e.member_id = pg_temp.u(210) and e.source_invoice_id <> current_setting('t.x')::uuid), false);
  -- the first sale was called off, and its credit pays the second one
  v_note := public.invoice_credit_note_whole_core(pg_temp.u(101), current_setting('t.x')::uuid, (select m from public.members m where m.id = pg_temp.u(201)), pg_temp.u(1033));
  perform set_config('t.c10', pg_temp.gather(10, array[current_setting('t.y')::uuid, v_note])::text, false);
end $s$;
create function pg_temp.of(k text) returns text language sql as $f$
  select e.state from public.session_entitlements e where e.source_invoice_id = current_setting(k)::uuid
$f$;
select is((select total_cents from public.invoices where id = current_setting('t.c10')::uuid), 0, 'a credit takes the whole price off');
select is(pg_temp.of('t.y'), 'active', '... so the pass is valid at once: no payment will ever come');
select isnt(pg_temp.of('t.x'), 'active', '... and the pass that was called off is not');
do $s$ begin perform pg_temp.must(pg_temp.run_as(1, format('select public.void_invoice(%L)::text', current_setting('t.c10')))); end $s$;
select is(pg_temp.of('t.y'), 'pending', 'that invoice is voided: the pass is to be paid again');
-- where payments are approved, that collective invoice waits for its yes: a pass, and an order through the same answer
create function pg_temp.asked(p_yes boolean) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.respond_to_event(%L, %L)::text', e.id, p_yes)) from public.events e
   where e.workspace_id = pg_temp.u(101) and e.status = 'pending' and e.payload ->> 'invoice_id' = current_setting('t.c10') and e.payload ->> 'kind' = 'settlement'
$f$;
create function pg_temp.of_order() returns text language sql as $f$
  select public.customer_order_payment(o) ->> 'state' from public.customer_orders o where o.id = current_setting('t.order')::uuid
$f$;
create function pg_temp.regroup() returns void language sql as $f$
  select set_config('t.c10', pg_temp.gather(10, array(select i.id from public.invoices i
    where i.id in (current_setting('t.y')::uuid, current_setting('t.o')::uuid) or i.credit_of_invoice_id in (current_setting('t.x')::uuid, current_setting('t.z')::uuid)))::text, false)
$f$;
do $s$ declare v_o text; v_prep jsonb; begin
  -- an order of 60.00 with its invoice t.o, and one more sale of 60.00 that was called off, t.z: the two credits pay the pass and the order
  update public.workspaces set feature_flags = feature_flags || '{"customerQuotes": true, "salesOrders": true}' where id = pg_temp.u(101);
  v_o := pg_temp.must(pg_temp.run_as(1, format($q$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-1', 'Work', %L::jsonb)::text$q$,
    pg_temp.u(101), pg_temp.u(210), jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1', 'unit_price', '50', 'vat_rate_id', pg_temp.u(601),
      'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))))::jsonb ->> 'order_id';
  perform pg_temp.must(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o)));
  v_prep := pg_temp.must(pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), v_o,
    public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 10)))::jsonb;
  perform pg_temp.must(pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), v_o, v_prep ->> 'draft_revision', pg_temp.u(1038))));
  perform set_config('t.order', v_o, false);
  perform set_config('t.o', (select invoice_id::text from public.customer_order_invoicings where order_id = v_o::uuid), false);
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1036), pg_temp.u(210), pg_temp.u(901), 'settled')));
  perform set_config('t.z', (select e.source_invoice_id::text from public.session_entitlements e where e.member_id = pg_temp.u(210)
    and e.source_invoice_id not in (current_setting('t.x')::uuid, current_setting('t.y')::uuid)), false);
  perform public.invoice_credit_note_whole_core(pg_temp.u(101), current_setting('t.z')::uuid, (select m from public.members m where m.id = pg_temp.u(201)), pg_temp.u(1037));
  insert into public.validation_policies (workspace_id, event_type) values (pg_temp.u(101), 'invoice_payment');
  perform pg_temp.regroup();
end $s$;
select is(pg_temp.of('t.y') || ' ' || pg_temp.of_order(), 'pending unpaid', 'where payments are approved it owes nothing and still waits: the pass and the order are unpaid');
select is(pg_temp.asked(false), 'ok', 'the request is refused');
select is(pg_temp.of('t.y') || ' ' || pg_temp.of_order(), 'pending unpaid', '... and they stay unpaid');
do $s$ begin perform pg_temp.regroup(); end $s$;
select is(pg_temp.asked(true), 'ok', 'asked again, the answer is yes');
select is(pg_temp.of('t.y') || ' ' || pg_temp.of_order(), 'active paid', '... and both are paid');
select is(split_part(pg_temp.account(10), ' ', 2), '0', '... and the credits that paid them are not to be paid back as well');
do $s$ begin
  delete from public.validation_policies where workspace_id = pg_temp.u(101);
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1034), pg_temp.u(212), pg_temp.u(901), 'settled')));
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1035), pg_temp.u(212), pg_temp.u(901), 'settled')));
  insert into public.validation_policies (workspace_id, event_type) values (pg_temp.u(101), 'invoice_payment');
  perform set_config('t.c12', pg_temp.gather(12, (select array_agg(e.source_invoice_id) from public.session_entitlements e where e.member_id = pg_temp.u(212) and e.source_invoice_id is not null))::text, false);
  delete from public.validation_policies where workspace_id = pg_temp.u(101);
  perform pg_temp.pay(12, current_setting('t.c12')::uuid, 12000);
end $s$;
select is((select string_agg(state, ' ') from public.session_entitlements where member_id = pg_temp.u(212) and source_invoice_id is not null), 'active active', 'paid while its request still waited');
do $s$ begin perform public.release_invoice_payment((select e.id from public.events e where e.workspace_id = pg_temp.u(101) and e.payload ->> 'invoice_id' = current_setting('t.c12') and e.payload ->> 'kind' = 'settlement')); end $s$;
select is((select string_agg(state, ' ') from public.session_entitlements where member_id = pg_temp.u(212) and source_invoice_id is not null), 'pending pending', 'the request is refused: its invoices stand alone again, unpaid');

-- ── 6: the day it was paid, the VAT rate of that day, the work of a service ──
do $s$ declare d date := public.workspace_today(pg_temp.u(101)); begin
  perform set_config('t.i', (pg_temp.dep(9)).invoice_id::text, false);
  perform pg_temp.back(array[current_setting('t.c9')::uuid]);
  insert into public.service_fulfilments (id, workspace_id, subject_member_id, source_kind, source_id, source_line_id, scope)
  values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(209), 'invoice', current_setting('t.i')::uuid, pg_temp.u(801), '{}');
end $s$;
create function pg_temp.rate_seen() returns text language sql as $f$
  select format('%s %s', coalesce((select a.completed_on - public.workspace_today(pg_temp.u(101)) from public.invoice_paid_answer(current_setting('t.i')::uuid) a)::text, 'unknown'),
    public.deposit_paid_at_another_rate(current_setting('t.i')::uuid, pg_temp.u(601), public.workspace_today(pg_temp.u(101)) - 3, 10))
$f$;
create function pg_temp.served() returns text language sql as $f$
  select public.service_fulfilment_json(f) #>> '{invoices,0,paid_cents}' from public.service_fulfilments f where f.id = pg_temp.u(801)
$f$;
select is(pg_temp.rate_seen() || ' ' || pg_temp.served(), 'unknown f 0', 'unpaid: no day, no other rate, nothing paid of the work');
do $s$ begin perform pg_temp.pay(9, current_setting('t.c9')::uuid, 4000, 'under_accepted', public.workspace_today(pg_temp.u(101)) - 2); end $s$;
select is(pg_temp.rate_seen() || ' ' || pg_temp.served(), 'unknown f 0', 'a part of the collective invoice says no more');
do $s$ begin perform pg_temp.pay(9, current_setting('t.c9')::uuid, 5000, 'exact', public.workspace_today(pg_temp.u(101)) - 1); end $s$;
select is(pg_temp.rate_seen(), '-1 t', 'completed yesterday: the deposit was paid that day, and the rate had changed');
select is(pg_temp.served(), '1500', 'the work is paid with its own amount');
select is(public.deposit_paid_at_another_rate(current_setting('t.i')::uuid, pg_temp.u(601), public.workspace_today(pg_temp.u(101)) - 3, 20), false, 'at the same rate there is nothing to say');
select is(public.deposit_paid_at_another_rate(current_setting('t.i')::uuid, pg_temp.u(601), public.workspace_today(pg_temp.u(101)), 10), false, '... nor when it was paid before the day of the deposit');

-- the final invoice names that day beside the part paid in advance at the old rate
create function pg_temp.paid_on_words() returns text language plpgsql as $f$
declare d date := public.workspace_today(pg_temp.u(101)); v jsonb;
begin
  v := public.deposit_rate_pairs(
    jsonb_populate_record(null::public.standalone_invoice_drafts, jsonb_build_object('id', pg_temp.u(802), 'workspace_id', pg_temp.u(101), 'service_date', d,
      'lines', jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(803), 'vat_rate_id', pg_temp.u(603))))),
    jsonb_build_array(jsonb_build_object('label', 'Massage', 'vat_percent', 20, 'vat_category', 'S', 'commercial', jsonb_build_object('line_id', pg_temp.u(803),
      'unit_price', jsonb_build_object('basis', 'net', 'amount', '50'), 'tax_facts', '{}'::jsonb,
      'amounts', jsonb_build_object('net_minor', '5000', 'tax_minor', '1000', 'gross_minor', '6000')))),
    jsonb_build_array(jsonb_build_object('label', 'Arrhes', 'vat_percent', 10, 'vat_category', 'S', 'commercial', jsonb_build_object('line_id', pg_temp.u(804),
      'unit_price', jsonb_build_object('basis', 'net', 'amount', '-10'), 'tax_facts', jsonb_build_object('tax_point', d - 3),
      'deposit', jsonb_build_object('invoice_id', current_setting('t.i'), 'for', 'service'),
      'amounts', jsonb_build_object('net_minor', '-1000', 'tax_minor', '-100', 'gross_minor', '-1100')))), 'EUR');
  return coalesce((select x ->> 'label' from jsonb_array_elements(v) x where x #>> '{commercial,deposit,role}' = 'rate_paid'), 'none: ' || coalesce(v::text, 'null'));
end $f$;
do $s$ declare d date := public.workspace_today(pg_temp.u(101)); begin
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, valid_to)
  values (pg_temp.u(602), pg_temp.u(101), 'Reduced', 10, 'S', false, true, '2000-01-01', d);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id)
  values (pg_temp.u(603), pg_temp.u(101), 'Reduced', 20, 'S', false, true, d, pg_temp.u(602));
  insert into public.customer_quotes (id, workspace_id, subject_member_id) values (pg_temp.u(805), pg_temp.u(101), pg_temp.u(209));
  insert into public.customer_quote_deposits (workspace_id, quote_id, invoice_id, percent, amount_minor, currency, asked_by_member_id)
  values (pg_temp.u(101), pg_temp.u(805), current_setting('t.i')::uuid, 25, 1500, 'EUR', pg_temp.u(201));
end $s$;
select is(pg_temp.paid_on_words(), 'Part payée d''avance le ' || to_char(public.workspace_today(pg_temp.u(101)) - 1, 'DD/MM/YYYY') || ', à 10 % de TVA',
  'the final invoice names the day the collective invoice was completed');

-- ── 7: records of before, brought up to date once ────────────────────────
-- the migration's own statement, run over payments that came while nobody asked
create function pg_temp.catch_up() returns void language plpgsql as $f$
declare
  v record;
  v_quiet boolean := false;
  v_done int := 0;
  v_left int;
begin
  for v in
    select x.id, x.workspace_id, x.pass, x.place from (
      select i.id, i.workspace_id,
             exists (select 1 from public.session_entitlements e where e.source_invoice_id = i.id and e.state = 'pending')
               and not exists (select 1 from public.session_entitlements e where e.source_invoice_id = i.id and e.state = 'pending'
                 and case when e.product ->> 'validity_days' is null then e.valid_until
                          else coalesce(a.completed_on + (e.product ->> 'validity_days')::int - 1, e.valid_until) end
                     < public.workspace_today(i.workspace_id)) as pass,
             exists (select 1 from public.session_deposits d where d.invoice_id = i.id and d.state = 'held' and d.hold_until > now())
               or exists (select 1 from public.session_place_purchases d where d.invoice_id = i.id and d.state = 'held' and d.hold_until > now()) as place
        from public.invoices i cross join lateral public.invoice_paid_answer(i.id) a
       where i.settled_by_invoice_id is not null and (a.whole or a.given_up)
         and (exists (select 1 from public.session_entitlements e where e.source_invoice_id = i.id)
              or exists (select 1 from public.session_deposits d where d.invoice_id = i.id)
              or exists (select 1 from public.session_place_purchases d where d.invoice_id = i.id))) x
     where x.pass or x.place order by x.id
  loop
    if v.place then
      if not v_quiet then
        execute 'alter table public.session_bookings disable trigger session_bookings_notices';
        v_quiet := true;
      end if;
      perform public.session_deposits_follow_settlement(v.id);
      perform public.session_place_purchases_follow(v.id);
    end if;
    if v.pass then
      perform public.session_entitlements_follow_settlement(v.workspace_id, v.id);
    end if;
    v_done := v_done + 1;
  end loop;
  if v_quiet then
    set constraints all immediate;
    execute 'alter table public.session_bookings enable trigger session_bookings_notices';
  end if;
  select count(*) into v_left
    from (select e.source_invoice_id as id from public.session_entitlements e where e.state = 'pending'
          union select d.invoice_id from public.session_deposits d where d.state = 'lapsed'
          union select d.invoice_id from public.session_place_purchases d where d.state = 'lapsed') x
    join public.invoices i on i.id = x.id and i.settled_by_invoice_id is not null
   cross join lateral public.invoice_paid_answer(i.id) a where a.whole or a.given_up or a.cents > 0;
  raise notice 'paid through a collective invoice: % brought up to date, % ran out and are left as they are', v_done, v_left;
end
$f$;
do $s$ begin
  -- person 11: the holds still run. Person 6: they ran out. Person 3: two passes paid ninety days ago
  perform pg_temp.buys(11);
  perform set_config('t.c11', pg_temp.gather(11, pg_temp.invs(11))::text, false);
  perform pg_temp.must(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1041 + g), pg_temp.u(203), pg_temp.u(901), 'settled')))
    from generate_series(1, 2) g;
  perform set_config('t.c3', pg_temp.gather(3, (select array_agg(e.source_invoice_id) from public.session_entitlements e
    join public.invoices i on i.id = e.source_invoice_id where e.member_id = pg_temp.u(203) and e.product_id = pg_temp.u(901) and i.id <> (pg_temp.invs(3))[1]))::text, false);
  set constraints all immediate;
  alter table public.invoice_matches disable trigger session_deposits_on_settlement;
  alter table public.invoice_matches disable trigger session_entitlements_on_settlement;
  alter table public.invoice_matches disable trigger session_place_purchases_on_settlement;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status) values
    (pg_temp.u(101), current_setting('t.c11')::uuid, 9000, 'exact', 'confirmed'),
    (pg_temp.u(101), current_setting('t.c6')::uuid, 9000, 'exact', 'confirmed'),
    (pg_temp.u(101), current_setting('t.c3')::uuid, 12000, 'exact', 'confirmed');
  alter table public.invoice_matches enable trigger session_deposits_on_settlement;
  alter table public.invoice_matches enable trigger session_entitlements_on_settlement;
  alter table public.invoice_matches enable trigger session_place_purchases_on_settlement;
  set local session_replication_role = replica;
  update public.invoice_matches set matched_at = now() - interval '90 days' where invoice_id = current_setting('t.c3')::uuid;
  set local session_replication_role = origin;
  perform set_config('t.notices', (select count(*)::text from public.session_notices), false);
  perform pg_temp.catch_up();
end $s$;
select is(pg_temp.st(11), 'active | paid scheduled booked | paid booked | 0 0', 'what waited although its money was there counts now');
select is((select count(*)::text from public.session_notices), current_setting('t.notices'), '... and nobody is told');
select is((select tgenabled::text from pg_trigger where tgname = 'session_bookings_notices' and tgrelid = 'public.session_bookings'::regclass), 'O', '... while later bookings are told again');
select is((pg_temp.dep(6)).late_minor + (pg_temp.pp(6)).late_minor, 0::bigint, 'what ran out before stays as it is');
select is((select string_agg(distinct e.state, ' ') from public.session_entitlements e join public.invoices i on i.id = e.source_invoice_id where i.settled_by_invoice_id = current_setting('t.c3')::uuid),
  'pending', '... and so does a pass whose sixty days would be over');

select * from finish();
rollback;
