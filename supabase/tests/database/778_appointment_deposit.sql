-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3637 (appointment deposit): an appointment whose service asks a deposit is held while its deposit invoice is paid.
-- Refused before anything is written or numbered where the country invoices no deposit, or the credit notes are off; in
-- France the time is held, the price frozen and the deposit invoiced as one line; a held time is not offered; settled in
-- time, the appointment is confirmed, a match waiting for its validator confirms nothing; a hold that lapses is credited
-- in full and frees the time; a payment after the lapse stays the person's credit and opens a reconciliation that only
-- whoever manages the billing settles. Rolled back.
begin;
select plan(34);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036377' || lpad(n::text, 4, '0'))::uuid;
$$;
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
    v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.book(p_ws int, p_req int, p_service int, p_hh text, p_member int) returns text language sql as $f$
  select format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req),
                pg_temp.u(p_service), pg_temp.u(501), pg_temp.at(p_hh), pg_temp.u(p_member))
$f$;
create function pg_temp.book_next_day(p_req int, p_hh text, p_member int) returns text language sql as $f$
  select format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                pg_temp.u(301), pg_temp.u(501), ((pg_temp.d() + 1) + p_hh::time) at time zone 'Europe/Paris', pg_temp.u(p_member))
$f$;
create function pg_temp.times(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format(
    $q$select coalesce(string_agg(to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.starts_at), '')
         from public.session_free_times_v1(%L, %L, %L, %L) f$q$,
    pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.d()))
$f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- the deposit of member m's appointment at [p_hh]
create function pg_temp.dep(p_hh text, m int) returns public.session_deposits language sql as $f$
  select d.* from public.session_deposits d join public.sessions s on s.id = d.session_id
    join public.session_bookings b on b.id = d.booking_id
   where s.workspace_id = pg_temp.u(101) and s.starts_at = pg_temp.at(p_hh) and b.member_id = pg_temp.u(200 + m)
$f$;
-- the hold of that appointment ended a minute ago
create function pg_temp.end_hold(p_hh text, m int) returns void language sql as $f$
  update public.sessions set hold_until = now() - interval '1 minute' where id = (pg_temp.dep(p_hh, m)).session_id;
  update public.session_deposits set hold_until = now() - interval '1 minute' where id = (pg_temp.dep(p_hh, m)).id;
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora, members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'dep3637-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
-- a studio in France, and one in Germany, where no deposit is invoiced
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Acompte', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "onlinePayments": true, "services": true, "sessions": true, "sessionAppointments": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Studio Anzahlung', 'DE', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionAppointments": true}',
   '{"member": ["makeReservations"]}', 'not_subject', '', '', 'Hauptstraße 1', 'Leipzig', '04109', 'Hauptstraße 1, 04109 Leipzig', 'de');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(211), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(212), pg_temp.u(102), pg_temp.u(2), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (pg_temp.u(2), pg_temp.u(3), pg_temp.u(4));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
-- a massage of an hour at 60.00, a quarter of it as a deposit, 15 minutes kept after, every 30 minutes; a coaching online
-- at 30.00 that asks none (the business's share is 0); the same massage in Germany
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity,
                             room_kind, delivery, session_buffer_after_minutes, session_step_minutes, session_deposit_percent) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'treatment', 'on_site', 15, 30, 25),
  (pg_temp.u(302), pg_temp.u(101), 'Coaching', 3000, pg_temp.u(601), 30, 'appointment', 1, null, 'online', null, null, null),
  (pg_temp.u(311), pg_temp.u(102), 'Massage', 6000, null, 60, 'appointment', 1, null, 'online', null, null, 25);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin 1', 'treatment', 1);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Eva'), (pg_temp.u(511), pg_temp.u(102), 'Ute');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302)),
  (pg_temp.u(102), pg_temp.u(511), pg_temp.u(311));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available) values
  (pg_temp.u(101), pg_temp.u(501), extract(isodow from pg_temp.d())::int, null, '09:00', '13:00', true),
  (pg_temp.u(101), pg_temp.u(501), extract(isodow from pg_temp.d() + 1)::int, null, '09:00', '13:00', true),
  (pg_temp.u(101), pg_temp.u(502), extract(isodow from pg_temp.d())::int, null, '09:00', '13:00', true),
  (pg_temp.u(102), pg_temp.u(511), extract(isodow from pg_temp.d())::int, null, '09:00', '13:00', true);

-- ── refused before anything is written ──────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(102),
            pg_temp.u(900), pg_temp.u(311), pg_temp.u(511), pg_temp.at('09:00'), pg_temp.u(212))),
          'ERR DKO08 deposit_unsupported', 'in Germany, where no deposit is invoiced, a massage that asks one is refused');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(102))
          + (select count(*)::int from public.sessions where workspace_id = pg_temp.u(102)), 0,
          'and nothing is written: no session, no invoice, no number taken');
select is(pg_temp.run_as(2, pg_temp.book(101, 901, 301, '09:00', 202)), 'ERR DKO08 deposit_unsupported',
          'in France, with the credit notes off, the deposit is refused too');
update public.workspaces set feature_flags = feature_flags || '{"invoiceCreditNotes": true}' where id = pg_temp.u(101);
update public.services set session_cancel_hours = 100 where id = pg_temp.u(301);
select is(pg_temp.run_as(4, pg_temp.book(101, 920, 301, '09:00', 204)), 'ERR DKO08 deposit_too_late',
          'a time whose free cancellation ends before its hold would is not held for a deposit');
update public.services set session_cancel_hours = null where id = pg_temp.u(301);

-- ── held while the deposit is paid ──────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.run_as(2, pg_temp.book(101, 902, 301, '09:00', 202)), 'state'), 'held',
          'Bruno books the 9:00 massage: his place is held');
select is((select format('%s %s %s %s', s.state, s.offered_price_minor, s.currency, s.hold_until <= now() + interval '30 minutes')
             from public.sessions s where s.id = (pg_temp.dep('09:00', 2)).session_id),
          'held_for_payment 6000 EUR t', 'the session is held for 30 minutes at most, its price frozen');
select is((select format('%s %s %s %s', i.total_cents, i.lines -> 0 ->> 'label', i.source, m.id = pg_temp.u(202))
             from public.invoices i join public.members m on m.id = i.member_id where i.id = (pg_temp.dep('09:00', 2)).invoice_id),
          '1500 Arrhes : Massage standalone t',
          'a quarter of the price is invoiced to Bruno as one line, in French, named as France names a deposit: arrhes');
select is(pg_temp.times(3), '10:30,11:00,11:30,12:00', 'the held time is offered to nobody else');
select is(pg_temp.f(pg_temp.run_as(2, pg_temp.book(101, 902, 301, '09:00', 202)), 'replayed'), 'true',
          'the same request answers once');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 1, 'and issues no second invoice');
select is(pg_temp.run_as(2, pg_temp.book(101, 921, 301, '11:30', 202)), 'ERR DKO08 deposit_pending',
          'Bruno holds as many unpaid deposits as the business allows (1): another is refused until his is paid');
-- Clara books a coaching (in its own statement, so the next one reads what it wrote)
do $$ begin
  perform set_config('t.coaching', pg_temp.f(pg_temp.run_as(3, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text',
            pg_temp.u(101), pg_temp.u(903), pg_temp.u(302), pg_temp.u(502), pg_temp.at('12:30'), pg_temp.u(203))), 'session_id'), true);
end $$;
select is((select format('%s %s %s', b.state, s.offered_price_minor, (select count(*) from public.session_deposits d where d.session_id = s.id))
             from public.sessions s join public.session_bookings b on b.session_id = s.id
            where s.id = current_setting('t.coaching')::uuid),
          'booked 3000 0', 'a coaching that asks no deposit is booked at once, its price frozen, nothing invoiced');

-- ── confirmed by the settlement ─────────────────────────────────────────────────────────────────────────────────────
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
values (pg_temp.u(101), (pg_temp.dep('09:00', 2)).invoice_id, 1500, 'exact', 'pending');
select is((pg_temp.dep('09:00', 2)).state, 'held', 'a payment waiting for its validator confirms nothing');
update public.invoice_matches set status = 'confirmed' where invoice_id = (pg_temp.dep('09:00', 2)).invoice_id;
select is((select format('%s %s %s', d.state, s.state, b.state) from public.session_deposits d
             join public.sessions s on s.id = d.session_id join public.session_bookings b on b.id = d.booking_id
            where d.id = (pg_temp.dep('09:00', 2)).id),
          'paid scheduled booked', 'the deposit settled in time confirms the appointment');

-- ── a hold that lapses ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.run_as(3, pg_temp.book(101, 904, 301, '10:30', 203)), 'state'), 'held', 'Clara holds the 10:30');
select is(pg_temp.times(4), '12:00', 'nobody else is offered it, nor what its buffer reaches');
do $$ begin perform pg_temp.end_hold('10:30', 3); end $$;
select is(public.session_deposit_holds_tick()::text, '{"holds_lapsed": 1}', 'her hold ends unpaid');
select is((select format('%s %s', c.total_cents, c.credit_of_invoice_id = (pg_temp.dep('10:30', 3)).invoice_id)
             from public.invoices c where c.id = (pg_temp.dep('10:30', 3)).credit_note_id),
          '-1500 t', 'her deposit invoice is credited in full: nothing is owed');
select is((select format('%s %s %s', d.state, s.state, b.state) from public.session_deposits d
             join public.sessions s on s.id = d.session_id join public.session_bookings b on b.id = d.booking_id
            where d.id = (pg_temp.dep('10:30', 3)).id),
          'lapsed expired cancelled', 'the session expires and her booking is cancelled');
select is(pg_temp.times(4), '10:30,11:00,11:30,12:00', 'and the 10:30 is free again');

-- ── money after the lapse ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.run_as(4, pg_temp.book(101, 905, 301, '10:30', 204)), 'state'), 'held', 'Dora holds the 10:30');
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, period, issued_at, kind, source, service_date, due_on)
values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(204), pg_temp.u(201), 'DEP-OTHER', 'Other', '[]'::jsonb, 1000, 'EUR', 'Dora',
        'Studio Acompte', 'Owner', 'sig', null, now() + interval '1 hour', 'full', 'standalone', public.workspace_today(pg_temp.u(101)),
        public.workspace_today(pg_temp.u(101)) + 10);
select is(pg_temp.run_as(4, format($q$select reused::text from public.open_standalone_payment_intent_v1(%L, %L, 'stripe', 2500,
            'EUR', %L, array[%L, %L]::uuid[])$q$, pg_temp.u(101), pg_temp.u(204), pg_temp.u(906), (pg_temp.dep('10:30', 4)).invoice_id,
            pg_temp.u(701))),
          'false', 'and starts paying her deposit online, with another invoice of hers');
do $$ begin
  perform pg_temp.end_hold('10:30', 4);
  perform public.session_deposit_holds_tick();
  perform public.settle_online_payment('stripe', (select order_id from public.payment_intents where request_id = pg_temp.u(906)),
                                       'cap-3637', 2500);
end $$;
select is((select format('%s %s', l.allocation_mode, l.amount_cents - public.payment_used_cents(l.id))
             from public.ledger_entries l join public.payment_intents p on p.ledger_entry_id = l.id where p.request_id = pg_temp.u(906)),
          'explicit 2500', 'the money captured after her hold lapsed is her credit, applied to nothing');
select is((select format('%s %s %s %s', d.state, d.reconcile_state, d.late_minor, d.late_sources -> 0 ->> 'kind')
             from public.session_deposits d where d.id = (pg_temp.dep('10:30', 4)).id),
          'lapsed open 1500 payment', 'its reconciliation counts the deposit''s share of the payment only; the booking stays cancelled');
select is(pg_temp.run_as(4, format($q$select public.session_deposit_reconcile_v1(%L, %L, 'refunded', '')::text$q$,
            pg_temp.u(101), (pg_temp.dep('10:30', 4)).id)), 'ERR DKO08 not_allowed',
          'only whoever manages the billing settles it');
select is(pg_temp.f(pg_temp.run_as(1, format($q$select public.session_deposit_reconcile_v1(%L, %L, 'kept_as_credit', 'on account')::text$q$,
            pg_temp.u(101), (pg_temp.dep('10:30', 4)).id)), 'state'), 'kept_as_credit', 'the owner keeps it as her credit');
select is(pg_temp.run_as(1, format($q$select jsonb_array_length(public.session_deposit_reconciliations_v1(%L))::text$q$,
            pg_temp.u(101))) || ' ' || pg_temp.run_as(4, format($q$select public.session_deposit_reconciliations_v1(%L)::text$q$,
            pg_temp.u(101))), '1 ERR DKN01', 'the reconciliations are read by whoever reads the finances, not by Dora');

-- a payment that settles a credited deposit invoice later (a declaration approved after the lapse) is late money too
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
select pg_temp.u(101), d.invoice_id, 1500, 'exact', 'confirmed' from public.session_deposits d
 where d.workspace_id = pg_temp.u(101) and d.state = 'lapsed' and d.reconcile_state is null;
select is((select string_agg(format('%s %s', d.reconcile_state, d.late_sources -> 0 ->> 'kind'), ',')
             from public.session_deposits d where d.workspace_id = pg_temp.u(101) and d.late_sources -> 0 ->> 'kind' = 'match'),
          'open match', 'a match on the credited invoice opens its reconciliation');

-- the business allows two unpaid deposits: Clara holds two, a third is refused naming the limit
select is(pg_temp.f(pg_temp.run_as(3, pg_temp.book(101, 922, 301, '11:00', 203)), 'state'), 'held', 'Clara holds the 11:00');
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'sessions.appointment_max_unpaid_deposits', '2'::jsonb);
select is(pg_temp.f(pg_temp.run_as(3, pg_temp.book_next_day(923, '09:00', 203)), 'state'), 'held',
          'with a limit of 2, she holds a second time the next day');
select is(pg_temp.run_as(3, pg_temp.book_next_day(924, '11:00', 203)), 'ERR DKO08 deposit_pending',
          'and a third is refused');

-- ── a deposit lowered by a credit note ──────────────────────────────────────────────────────────────────────────────
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on,
                             credit_of_invoice_id)
values (pg_temp.u(702), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'AV-3637', 'Credit', '[]'::jsonb, -500, 'EUR', 'Clara',
        'Studio Acompte', 'Owner', 'sig', null, 'full', 'standalone', public.workspace_today(pg_temp.u(101)),
        public.workspace_today(pg_temp.u(101)), (pg_temp.dep('11:00', 3)).invoice_id);
select is((pg_temp.dep('11:00', 3)).state, 'held', 'Clara''s deposit of 15.00 is credited 5.00: that alone confirms nothing');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
values (pg_temp.u(101), (pg_temp.dep('11:00', 3)).invoice_id, 1000, 'exact', 'confirmed');
select is((select format('%s %s %s', d.state, s.state, b.state) from public.session_deposits d
             join public.sessions s on s.id = d.session_id join public.session_bookings b on b.id = d.booking_id
            where d.id = (pg_temp.dep('11:00', 3)).id),
          'paid scheduled booked', 'the 10.00 left, paid, confirm the appointment');

select is((select bool_or(has_function_privilege('authenticated', p.oid, 'execute'))
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('session_deposit_holds_tick', 'invoice_credit_note_whole_core',
                                                         'session_deposit_issue', 'session_deposit_lapse')),
          false, 'the lapse, the server''s credit note and the deposit issue are not a client''s to call');

select * from finish();
rollback;
