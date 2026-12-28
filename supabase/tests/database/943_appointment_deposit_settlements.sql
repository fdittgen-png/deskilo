-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How an appointment's deposit is settled and returned, in a French studio, for the paths the deposit tests before
-- this one left out. A deposit of the whole price leaves nothing to invoice once the appointment took place: the
-- outcome is applied with no remainder invoice and no problem noted, the person is billed the price once, and asking
-- for the remainder again issues nothing. A held deposit paid online before its hold ends (the payment opened on the
-- deposit invoice, then captured by the provider's callback) confirms the appointment, and the same callback again
-- changes nothing: no second credit, no second match. A paid deposit returned because the person cancelled in time is
-- a credit note left open: nothing is marked refunded, the deposit's late-money reconciliation does not apply to it,
-- the person cannot refund it to themselves, and whoever manages the billing refunds it as any credit note. At the
-- till, a payment of the deposit invoice in cash in an open session confirms the appointment at once, even where
-- invoice payments wait for a validator; another tender waits and confirms nothing until it is accepted. Rolled back.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00053390' || lpad(n::text, 4, '0'))::uuid;
$$;
-- three days ahead in the studio's own day, so every hour of the pipeline's clock books the same times
create function pg_temp.d(p_day int default 0) returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3 + p_day
$$;
create function pg_temp.at(p_hh text, p_day int default 0) returns timestamptz language sql stable as $$
  select (pg_temp.d(p_day) + p_hh::time) at time zone 'Europe/Paris'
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
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- person m books service [p_svc] at [p_hh] on day [p_day] under request [p_req]
create function pg_temp.book(m int, p_req int, p_svc int, p_hh text, p_day int default 0) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
           pg_temp.u(p_req), pg_temp.u(p_svc), pg_temp.u(501), pg_temp.at(p_hh, p_day), pg_temp.u(200 + m)))
$f$;
-- the deposit of person m's appointment at [p_hh] on day [p_day]
create function pg_temp.dep(p_hh text, m int, p_day int default 0) returns public.session_deposits language sql as $f$
  select d.* from public.session_deposits d join public.sessions s on s.id = d.session_id
    join public.session_bookings b on b.id = d.booking_id
   where s.workspace_id = pg_temp.u(101) and s.starts_at = pg_temp.at(p_hh, p_day) and b.member_id = pg_temp.u(200 + m)
$f$;
-- the deposit, its session and its booking, as one text
create function pg_temp.states(p_hh text, m int, p_day int default 0) returns text language sql as $f$
  select format('%s %s %s', d.state, s.state, b.state) from public.session_deposits d
    join public.sessions s on s.id = d.session_id join public.session_bookings b on b.id = d.booking_id
   where d.id = (pg_temp.dep(p_hh, m, p_day)).id
$f$;
-- the owner pays the deposit invoice of person m's appointment at the till, in the open session, with [p_kind]
create function pg_temp.till_pay(p_req int, p_hh text, m int, p_kind text, p_day int default 0) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, %s, %L::jsonb)::text',
           pg_temp.u(101), pg_temp.u(p_req), current_setting('t.session'), (pg_temp.dep(p_hh, m, p_day)).invoice_id,
           (pg_temp.dep(p_hh, m, p_day)).amount_minor,
           jsonb_build_array(jsonb_build_object('kind', p_kind, 'amount_minor', (pg_temp.dep(p_hh, m, p_day)).amount_minor))))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner, who also works the till; 2 Bruno, 3 Clara, 4 Dora, 5 Eli, members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'depsettle-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Règlement', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true,
     "sessions": true, "sessionAppointments": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
-- no validator until the till section adds one for the invoice payments
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 5) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(1, 5) n);
-- the till runs without a fiscal register, the case in which France takes a payment of an invoice on a plain receipt
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
-- a massage of an hour at 60.00 asking a quarter as a deposit; a treatment of an hour at 60.00 paid whole in advance;
-- both in the one cabin, 15 minutes kept after, every 30 minutes, with Ana
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity,
                             room_kind, delivery, session_buffer_after_minutes, session_step_minutes, session_deposit_percent) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'treatment', 'on_site', 15, 30, 25),
  (pg_temp.u(302), pg_temp.u(101), 'Soin', 6000, pg_temp.u(601), 60, 'appointment', 1, 'treatment', 'on_site', 15, 30, 100);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin 1', 'treatment', 1);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), extract(isodow from pg_temp.d(k))::int, null, '09:00', '13:00', true
  from generate_series(0, 1) k;

-- ── a deposit of the whole price: nothing remains to invoice ────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(2, 900, 302, '09:00'), 'state'), 'held', 'Bruno holds the 9:00 treatment');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
values (pg_temp.u(101), (pg_temp.dep('09:00', 2)).invoice_id, 6000, 'exact', 'confirmed');
update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_via = 'roster'
 where id = (pg_temp.dep('09:00', 2)).booking_id;
update public.sessions set state = 'completed' where id = (pg_temp.dep('09:00', 2)).session_id;
select is((select format('%s %s %s %s %s', d.percent, d.amount_minor, d.outcome, d.remainder_invoice_id is null,
                         d.outcome_problem is null)
             from public.session_deposits d where d.id = (pg_temp.dep('09:00', 2)).id),
          '100 6000 applied t t',
          'its whole price was the deposit: attended, the deposit is applied and no remainder is invoiced, no problem noted');
select is((select format('%s %s', count(*), sum(i.total_cents)) from public.invoices i
            where i.workspace_id = pg_temp.u(101) and i.member_id = pg_temp.u(202)),
          '1 6000', 'Bruno is billed the price once: the deposit invoice alone');
select is(format('%s %s', public.session_deposit_remainder((pg_temp.dep('09:00', 2)).id) is null,
                 (select count(*) from public.invoices i where i.workspace_id = pg_temp.u(101) and i.member_id = pg_temp.u(202))),
          't 1', 'asked for the remainder again, nothing is issued');

-- ── settled in time by an online payment ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(3, 901, 301, '10:30'), 'state'), 'held', 'Clara holds the 10:30 massage');
select is(pg_temp.run_as(3, format($q$select reused::text from public.open_standalone_payment_intent_v1(%L, %L, 'stripe', 1500,
            'EUR', %L, array[%L]::uuid[])$q$, pg_temp.u(101), pg_temp.u(203), pg_temp.u(902), (pg_temp.dep('10:30', 3)).invoice_id)),
          'false', 'she pays her deposit online, the payment naming the deposit invoice');
do $$ begin
  perform public.settle_online_payment('stripe', (select order_id from public.payment_intents where request_id = pg_temp.u(902)),
                                       'cap-deposit-1', 1500);
end $$;
select is(pg_temp.states('10:30', 3) || ' ' || (select (p.claim_outcome -> 'applied' -> 0 ->> 'invoice_id')
                                                  = (pg_temp.dep('10:30', 3)).invoice_id::text
                                                  from public.payment_intents p where p.request_id = pg_temp.u(902))::text,
          'paid scheduled booked true', 'captured before her hold ended, the payment settles the deposit and confirms the appointment');
do $$ begin
  perform public.settle_online_payment('stripe', (select order_id from public.payment_intents where request_id = pg_temp.u(902)),
                                       'cap-deposit-1', 1500);
end $$;
select is((select format('%s %s %s',
                         (select count(*) from public.ledger_entries l where l.member_id = pg_temp.u(203) and l.kind = 'credit'),
                         (select m.paid_cents from public.invoice_matches m where m.invoice_id = d.invoice_id),
                         (select count(*) from public.invoice_match_payments j where j.invoice_id = d.invoice_id))
             from public.session_deposits d where d.id = (pg_temp.dep('10:30', 3)).id),
          '1 1500 1', 'the same callback again changes nothing: one credit, one match');

-- ── a returned deposit is a credit note, not a refund ───────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.run_as(3, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101),
            pg_temp.u(903), (pg_temp.dep('10:30', 3)).booking_id)), 'late'), 'false', 'Clara cancels her paid massage in time');
do $$ begin perform set_config('t.clara_cn', (pg_temp.dep('10:30', 3)).credit_note_id::text, true); end $$;
select is((select format('%s %s %s', d.outcome, c.total_cents, c.credit_of_invoice_id = d.invoice_id)
             from public.session_deposits d join public.invoices c on c.id = d.credit_note_id
            where d.id = (pg_temp.dep('10:30', 3)).id),
          'returned -1500 t', 'her deposit is returned by a credit note of the deposit invoice');
select is((select format('%s %s %s',
                         exists (select 1 from public.invoice_matches m where m.invoice_id = d.credit_note_id),
                         exists (select 1 from public.ledger_entries l where l.member_id = pg_temp.u(203) and l.category = 'refund'),
                         d.reconcile_state is null)
             from public.session_deposits d where d.id = (pg_temp.dep('10:30', 3)).id),
          'f f t', 'the credit note stays open: nothing is refunded or marked refunded by the return itself');
select is(pg_temp.run_as(1, format($q$select public.session_deposit_reconcile_v1(%L, %L, 'refunded', '')::text$q$,
            pg_temp.u(101), (pg_temp.dep('10:30', 3)).id)), 'ERR DKO08 not_allowed',
          'a returned deposit is not settled through the late-money reconciliation');
select is(pg_temp.run_as(3, format('select public.settle_credit_invoice(%L, %L)::text', current_setting('t.clara_cn'), 'to me'))
          like 'ERR%', true, 'Clara cannot refund her own credit note');
select is(pg_temp.run_as(1, format($q$select public.settle_credit_invoice(%L, %L)::text || 'done'$q$,
            current_setting('t.clara_cn'), 'bank transfer')), 'done', 'the owner refunds the credit note, as any credit note');
select is((select format('%s %s %s', m.resolution, m.paid_cents, m.status) from public.invoice_matches m
            where m.invoice_id = current_setting('t.clara_cn')::uuid)
          || ' ' || (select d.outcome from public.session_deposits d where d.id = (pg_temp.dep('10:30', 3)).id),
          'refunded 1500 confirmed returned', 'the refund is the credit note''s settlement; the deposit stays returned');

-- ── settled in time at the till ─────────────────────────────────────────────────────────────────────────────────────
-- from here on an invoice payment waits for a validator, whom the owner may be for their own act
insert into public.validation_policies (workspace_id, event_type, required_count, owner_may_self_validate)
values (pg_temp.u(101), 'invoice_payment', 1, true);
do $$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(1, format(
    'select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(101), pg_temp.u(910), 'Till 1')), 'till_id'), true);
end $$;
do $$ begin
  perform set_config('t.session', pg_temp.f(pg_temp.run_as(1, format(
    'select public.counter_session_open_v1(%L, %L, %L, %s, null::jsonb)::text', pg_temp.u(101), pg_temp.u(911),
    current_setting('t.till'), 10000)), 'session_id'), true);
end $$;
select is(pg_temp.f(pg_temp.book(4, 904, 301, '12:00'), 'state'), 'held', 'Dora holds the 12:00 massage');
select is(pg_temp.f(pg_temp.till_pay(905, '12:00', 4, 'cash'), 'due_after_minor'), '0',
          'the owner takes her deposit at the till in cash');
select is(pg_temp.states('12:00', 4) || ' ' || (select m.status from public.invoice_matches m
                                                 where m.invoice_id = (pg_temp.dep('12:00', 4)).invoice_id),
          'paid scheduled booked confirmed', 'cash in the drawer is confirmed at once: her appointment is confirmed');
select is(pg_temp.f(pg_temp.book(5, 906, 301, '09:00', 1), 'state'), 'held', 'Eli holds the 9:00 massage the next day');
select is(left(pg_temp.till_pay(907, '09:00', 5, 'other', 1), 1), '{', 'the owner takes his deposit at the till in another tender');
select is(pg_temp.states('09:00', 5, 1) || ' ' || (select m.status from public.invoice_matches m
                                                    where m.invoice_id = (pg_temp.dep('09:00', 5, 1)).invoice_id),
          'held held_for_payment held pending', 'another tender waits for its validator and confirms nothing');
select is(pg_temp.run_as(1, format($q$select public.respond_to_event(%L, true)::text || 'done'$q$,
            (select j.event_id from public.invoice_match_payments j where j.invoice_id = (pg_temp.dep('09:00', 5, 1)).invoice_id))),
          'done', 'the owner accepts the payment');
select is(pg_temp.states('09:00', 5, 1) || ' ' || (select m.status from public.invoice_matches m
                                                    where m.invoice_id = (pg_temp.dep('09:00', 5, 1)).invoice_id),
          'paid scheduled booked confirmed', 'accepted within the hold, the payment confirms his appointment');

-- ── the same till, in a British business: its own declaration opens it ───────────────────────────────────────────────
-- a business with invoices cannot change its country: the guard steps aside here, so that the same bookings serve twice
alter table public.workspaces disable trigger workspaces_money_locale_guard;
update public.workspaces set country_code = 'GB', currency_code = 'GBP', vat_id = 'GB123456789' where id = pg_temp.u(101);
update public.profiles set street = '1 High Street', postal_code = 'NW1 8AA', city = 'London', country_code = 'GB' where id = pg_temp.u(2);
alter table public.workspaces enable trigger workspaces_money_locale_guard;
delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'counter.fiscal_obligation';
select is(pg_temp.f(pg_temp.book(2, 908, 301, '10:30', 1), 'state'), 'held', 'Bruno holds the 10:30 massage the next day');
select is(left(pg_temp.till_pay(909, '10:30', 2, 'cash', 1), 9), 'ERR DKL01', 'nothing declared: the till takes no deposit');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
select is(pg_temp.f(pg_temp.till_pay(920, '10:30', 2, 'cash', 1), 'due_after_minor') || ' ' || pg_temp.states('10:30', 2, 1), '0 paid scheduled booked',
  'declared without a fiscal register, the deposit is taken and his appointment is confirmed');

select * from finish();
rollback;
