-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: every row is dated by the database's own clock; no assertion compares a day
--
-- One balance for each invoice: what was paid, what was given up, what waits for its approval, what may still be collected
-- and what goes back to the customer are the same on the order, in the list of the customers' page, in its sum, in the
-- figure of the overview, on the customer's own page and for the reminders. Three orders of 100.00: one credited whole of
-- which 40.00 were paid back, one whose last 60.00 were given up, one whose last 60.00 wait for their approval. Rolled back.
begin;
select plan(104);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00574200' || lpad(n::text, 4, '0'))::uuid;
$$;
-- one command as user n: its answer, or ERR with the state and the detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  execute 'reset role';
  return btrim('ERR ' || sqlstate || ' ' || coalesce(d, ''));
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'onebalance' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 owner; 2 an admin who issues invoices; 3 the customer, who reads the own page
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'One balance', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true,
          "invoiceCreditNotes": true, "reminderEmail": true, "moneyTab": true, "workspaceOverview": true,
          "dunning": true, "paymentReminders": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120', '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices", "viewFinances"], "member": ["makeReservations"]}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
-- 80.00 and a rate of 25 % make 100.00
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'A quarter', 25, 'S', true, true, '2000-01-01');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

create function pg_temp.today() returns date language sql stable security definer as $$ select public.workspace_today(pg_temp.u(101)) $$;
-- whether a payment and a payout wait for an approval from now on
create function pg_temp.approvals(p_on boolean) returns void language sql as $$
  delete from public.validation_policies where workspace_id = pg_temp.u(101) and event_type = 'invoice_payment';
  insert into public.validation_policies (workspace_id, event_type) select pg_temp.u(101), 'invoice_payment' where p_on;
$$;
-- an order of 100.00, confirmed and invoiced: the settings ob.o<k> and ob.i<k> name it and its invoice
-- a step of the fixture that was refused stops the file with its reason
create function pg_temp.must(p_answer text) returns text language plpgsql as $f$
begin
  if p_answer like 'ERR%' then raise exception 'the fixture was refused: %', p_answer; end if;
  return p_answer;
end $f$;
create function pg_temp.sale(k text) returns void language plpgsql as $f$
declare v_o text; v_prep jsonb;
begin
  v_o := pg_temp.must(pg_temp.as_user(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, %L, 'Work', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), 'PO-' || k, jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1', 'unit_price', '80', 'vat_rate_id', pg_temp.u(301),
      'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))))::jsonb ->> 'order_id';
  perform pg_temp.must(pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o)));
  v_prep := pg_temp.must(pg_temp.as_user(1, format($s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 10)::text$s$, pg_temp.u(101), v_o)))::jsonb;
  perform pg_temp.must(pg_temp.as_user(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$, pg_temp.u(101), v_o,
    v_prep ->> 'draft_revision', gen_random_uuid())));
  perform set_config('ob.o' || k, v_o, false);
  perform set_config('ob.i' || k, (select invoice_id::text from public.customer_order_invoicings where order_id = v_o::uuid), false);
end $f$;
create function pg_temp.inv(k text) returns uuid language sql as $$ select current_setting('ob.i' || k)::uuid $$;
-- money of the customer came in, and p_cents of it are matched with the invoice: the answer of the request
create function pg_temp.pay(k text, p_cents int, p_resolution text default 'under_accepted', p_received int default null) returns text language plpgsql as $f$
declare v uuid;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
  values (pg_temp.u(101), pg_temp.u(203), 'credit', 'payment', coalesce(p_received, p_cents), 'Transfer', to_char(pg_temp.today(), 'YYYY-MM'), 'explicit') returning id into v;
  return pg_temp.as_user(2, format('select public.match_invoice(%L, %L, %L, %L, %s)::text', pg_temp.inv(k), v, p_resolution, 'a note', p_cents));
end $f$;
-- the invoice credited by p_quantity of its one line: ob.i<p_note> names the credit note
create function pg_temp.credit(k text, p_quantity text, p_note text) returns void language sql as $$
  select set_config('ob.i' || p_note, pg_temp.as_user(1, format($s$select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text$s$,
      pg_temp.u(101), i.id, gen_random_uuid(),
      (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l)))::jsonb ->> 'invoice_id', false)
    from public.invoices i where i.id = pg_temp.inv(k)
$$;
create function pg_temp.pay_back(k text, p_cents int) returns text language sql as $$
  select pg_temp.as_user(2, format('select public.settle_credit_invoice(%L, %L, %s, pg_temp.today(), %L)::text', pg_temp.inv(k), 'back', p_cents, 'transfer'))
$$;
create function pg_temp.give_up(k text) returns text language sql as $$
  select pg_temp.as_user(2, format('select case when public.request_invoice_writeoff(%L, %L) is not null then %L end', pg_temp.inv(k), 'gone', 'asked'))
$$;
-- the owner answers the request of kind p_type that waits for the invoice
create function pg_temp.answer(k text, p_type text, p_accept boolean) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.respond_to_event(%L, %L)::text', e.id, p_accept)) from public.events e
   where e.workspace_id = pg_temp.u(101) and e.type = p_type and e.status = 'pending' and e.payload ->> 'invoice_id' = pg_temp.inv(k)::text
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── what each place says of an invoice ───────────────────────────────────
-- the balance: total, paid, credited, given up, waiting, to collect | to pay back, payout waiting
create function pg_temp.balance(k text) returns text language plpgsql as $f$
declare v text;
begin
  execute format($s$select concat_ws(' ', total, paid, credited, given_up, waiting, to_collect, '|', to_pay_back, payout_waiting, currency)
                      from public.invoice_balance(%L)$s$, pg_temp.inv(k)) into v;
  return v;
exception when undefined_function then return 'no balance';
end $f$;
-- the order: state, paid, open, given up
create function pg_temp.ordered(k text) returns text language sql as $$
  select concat_ws(' ', p ->> 'state', p ->> 'paid_minor', p ->> 'open_minor', p ->> 'given_up_minor')
    from (select pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('ob.o' || k)))::jsonb -> 'payment' as p) x
$$;
-- the list of the customers' page: state, still due, awaiting, payout waiting; or that it does not list it
create function pg_temp.listed(k text) returns text language sql as $$
  select coalesce((select concat_ws(' ', r ->> 'state', r ->> 'still_due_cents', r ->> 'awaiting_cents', r ->> 'refund_waiting_cents')
    from jsonb_array_elements(pg_temp.as_user(1, format('select public.business_receivables_page_v1(%L, %L)::text', pg_temp.u(101),
      (select currency from public.invoices where id = pg_temp.inv(k))))::jsonb -> 'rows') r
   where r ->> 'invoice_id' = pg_temp.inv(k)::text), 'not listed')
$$;
-- its sum: to collect, awaiting, receivable | to pay back, payout waiting
create function pg_temp.summed(p_currency text default 'EUR') returns text language sql as $$
  select concat_ws(' ', r ->> 'to_collect_cents', r ->> 'awaiting_cents', r ->> 'receivable_cents', '|', r ->> 'refund_due_cents', r ->> 'refund_waiting_cents')
    from jsonb_array_elements(pg_temp.as_user(1, format('select public.business_receivables_summary_v1(%L)::text', pg_temp.u(101)))::jsonb -> 'rows') r
   where r ->> 'currency' = p_currency
$$;
-- the overview: what customers owe in a currency
create function pg_temp.figure(p_currency text default 'EUR') returns text language sql as $$
  select coalesce((select a ->> 'amount_minor' from jsonb_array_elements(pg_temp.as_user(1, format('select public.kpi_open_receivables(%L, %L, %L)::text', pg_temp.u(101),
    to_char(pg_temp.today(), 'YYYY-MM'), to_char(pg_temp.today(), 'YYYY-MM')))::jsonb -> 'amounts') a where a ->> 'currency' = p_currency), '0')
$$;
-- the customer's own page: state, still due, awaiting | what comes back, what of it waits
create function pg_temp.own(k text) returns text language sql as $$
  select concat_ws(' ', r ->> 'state', r ->> 'still_due_cents', r ->> 'awaiting_cents', '|', r ->> 'refund_due_cents', r ->> 'refund_waiting_cents')
    from jsonb_array_elements(pg_temp.as_user(3, 'select public.my_finance_overview_v2()::text')::jsonb -> 'invoices') r
   where r ->> 'id' = pg_temp.inv(k)::text
$$;
-- the reminder, twenty days after the invoice was due: phase, hold, collectible, waiting, the level that is due
create function pg_temp.reminder(k text) returns text language sql as $$
  select concat_ws(' ', s ->> 'phase', coalesce(s ->> 'hold', 'free'), s ->> 'collectible_cents', s ->> 'pending_cents', coalesce(s ->> 'level_due', 'none'))
    from (select public.invoice_dunning_state_core(pg_temp.inv(k), now() + interval '30 days') as s) x
$$;

-- ── 1: a credit note of 100.00, of which 40.00 were paid back ────────────
do $s$ begin
  perform pg_temp.sale('a');
  perform pg_temp.pay('a', 10000, 'exact');
  perform pg_temp.credit('a', '1', 'na');
end $s$;
select is(pg_temp.listed('na'), 'refund_due 10000 0 0', 'the credit note is listed with 100.00 to pay back');
select is(pg_temp.pay_back('na', 4000), 'ok', '40.00 are paid back');
select is(pg_temp.balance('na'), '0 0 0 0 0 0 | 6000 0 EUR', '60.00 are left to pay back');
select is(pg_temp.balance('a'), '0 6000 10000 0 0 0 | 0 0 EUR', 'the invoice: credited whole, 60.00 of its money still here');
select is(pg_temp.ordered('a'), 'credited 0 0 0', 'the order is credited');
select is(pg_temp.listed('na'), 'refund_due 6000 0 0', 'the credit note stays on the list with the 60.00');
select is(pg_temp.summed(), '0 0 0 | 6000 0', '... and in its sum, apart from what customers owe');
select is(pg_temp.figure(), '0', '... which the overview does not count');
select is(pg_temp.own('na'), 'refunded 0 0 | 6000 0', 'the customer reads that 60.00 come back');
select is(pg_temp.reminder('a'), 'settled free 0 0 none', 'nobody is reminded');
do $s$ begin perform pg_temp.approvals(true); end $s$;
select is(pg_temp.pay_back('na', 5000), 'ok', 'a payout of 50.00 more is asked for');
select is(pg_temp.balance('na'), '0 0 0 0 0 0 | 1000 5000 EUR', '50.00 wait, 10.00 are left');
select is(pg_temp.listed('na'), 'refund_due 1000 0 5000', 'the list offers the 10.00 and shows the 50.00 beside them');
select is(pg_temp.summed(), '0 0 0 | 1000 5000', '... so does the sum');
select is(pg_temp.own('na'), 'refunded 0 0 | 1000 5000', '... and the customer''s own page');
select is(pg_temp.pay_back('na', 1000), 'ERR DKI06', 'while one waits no second payout is taken');
select is(pg_temp.answer('na', 'invoice_payment', false), 'ok', 'the payout is refused');
select is(pg_temp.listed('na'), 'refund_due 6000 0 0', 'the 60.00 are to be paid back again');
select is(pg_temp.pay_back('na', 6000), 'ok', 'all 60.00 are asked for');
select is(pg_temp.listed('na'), 'refund_due 0 0 6000', 'nothing is left to offer and the credit note is still listed');
select is(pg_temp.answer('na', 'invoice_payment', true), 'ok', 'the payout is approved');
select is(pg_temp.listed('na'), 'not listed', 'paid back whole, it leaves the list');
select is(pg_temp.balance('a'), '0 0 10000 0 0 0 | 0 0 EUR', '... and nothing of the invoice''s money is here any more');

-- ── 2: 40.00 of 100.00 paid, the other 60.00 given up ────────────────────
do $s$ begin
  perform pg_temp.approvals(false);
  perform pg_temp.sale('b');
  perform pg_temp.pay('b', 4000);
end $s$;
select is(pg_temp.reminder('b'), 'overdue free 6000 0 1', 'a reminder of 60.00 is due');
select is(pg_temp.give_up('b'), 'asked', 'giving up the rest is asked for');
select is(pg_temp.balance('b'), '10000 4000 0 0 0 6000 | 0 0 EUR', 'asked for, the 60.00 are still owed');
select is(pg_temp.figure(), '6000', '... and in the figure of the overview');
select is(pg_temp.answer('b', 'invoice_writeoff', false), 'ok', 'it is refused');
select is(pg_temp.ordered('b'), 'partly 4000 6000 0', 'the order is partly paid');
select is(pg_temp.give_up('b'), 'asked', 'it is asked for again');
select is(pg_temp.answer('b', 'invoice_writeoff', true), 'ok', '... and approved');
select is((select writeoff_cents::int from public.invoice_matches where invoice_id = pg_temp.inv('b')), 6000, 'the 60.00 are kept as the amount given up');
select is(pg_temp.balance('b'), '10000 4000 0 6000 0 0 | 0 0 EUR', '40.00 paid, 60.00 given up, nothing to collect');
select is(pg_temp.ordered('b'), 'given_up 4000 0 6000', 'the order says so and never paid');
select is(pg_temp.listed('b'), 'not listed', 'the list asks for nothing');
select is(coalesce(pg_temp.summed(), '0 0 0 | 0 0'), '0 0 0 | 0 0', '... nor does its sum');
select is(pg_temp.figure(), '0', '... nor the overview');
select is(pg_temp.own('b'), 'closed 0 0 |', 'the customer reads nothing to pay');
select is(pg_temp.reminder('b'), 'settled free 0 0 none', 'nobody is reminded');

-- ── 3: 40.00 paid, the other 60.00 wait for their approval ───────────────
do $s$ begin
  perform pg_temp.sale('c');
  perform pg_temp.pay('c', 4000);
  perform pg_temp.approvals(true);
end $s$;
select is(pg_temp.pay('c', 6000, 'exact'), 'ok', 'the other 60.00 come in and wait');
select is(pg_temp.balance('c'), '10000 4000 0 0 6000 0 | 0 0 EUR', '40.00 paid, 60.00 waiting, nothing to collect');
select is(pg_temp.ordered('c'), 'partly 4000 6000 0', 'the order counts what is confirmed');
select is(pg_temp.listed('c'), 'awaiting 0 6000 0', 'the list shows what waits');
select is(pg_temp.summed(), '0 6000 6000 | 0 0', '... so does its sum');
select is(pg_temp.figure(), '6000', '... and the overview');
select is(pg_temp.own('c'), 'partially_paid 0 6000 |', 'the customer reads that 60.00 wait');
select is(pg_temp.reminder('c'), 'overdue pending_payment 6000 6000 none', 'the payment that waits holds the reminder');
select is(pg_temp.as_user(1, format('select public.record_invoice_reminder(%L)::text', pg_temp.inv('c'))), 'ERR DKI06 {"hold": "pending_payment", "reason": "held"}', 'none is written by hand either');
select is(pg_temp.as_user(1, format('select public.begin_reminder_email_v1(%L, %L, 1, %L, %L)::text', pg_temp.u(101), pg_temp.inv('c'), 'en', pg_temp.u(901))),
  'ERR 22023', '... nor sent');
select is(pg_temp.answer('c', 'invoice_payment', false), 'ok', 'the payment is refused');
select is((select string_agg(x.kind || ' ' || x.amount_cents, ', ' order by x.kind, x.amount_cents) || ' = ' || sum(x.amount_cents)
             from public.customer_statement_items(pg_temp.u(101), pg_temp.u(203), now() + interval '30 days') x),
  'credit -6000, invoice 6000 = 0', 'the 60.00 that came in stay theirs, assigned to nothing, beside the 60.00 that are open');
select is(pg_temp.reminder('c'), 'overdue in_credit 6000 0 none', 'so the payment waits no more, and nobody is reminded who owes nothing on the whole');
select is(pg_temp.listed('c'), 'to_collect 6000 0 0', '... and listed so');
do $s$ begin perform pg_temp.pay('c', 6000, 'exact'); end $s$;
select is(pg_temp.answer('c', 'invoice_payment', true), 'ok', 'paid again, the payment is approved');
select is(pg_temp.balance('c'), '10000 10000 0 0 0 0 | 0 0 EUR', 'the invoice is paid');
select is(pg_temp.ordered('c'), 'paid 10000 0 0', '... and the order');
select is(pg_temp.listed('c'), 'not listed', '... and off the list');
select is(pg_temp.reminder('c'), 'settled free 0 0 none', '... and out of the reminders');

-- ── giving up and a payment that waits exclude each other ────────────────
do $s$ begin perform pg_temp.sale('d'); perform pg_temp.sale('e'); perform pg_temp.pay('e', 4000); end $s$;
select is(pg_temp.give_up('e'), 'ERR DKI17 {"waiting_cents": 4000}', 'while the first payment waits nothing is given up');
do $s$ begin perform pg_temp.approvals(false); perform pg_temp.pay('d', 4000); perform pg_temp.approvals(true); perform pg_temp.pay('d', 3000); end $s$;
select is(pg_temp.balance('d'), '10000 4000 0 0 3000 3000 | 0 0 EUR', '40.00 paid, 30.00 waiting, 30.00 to collect');
select is(pg_temp.reminder('d'), 'overdue pending_payment 6000 3000 none', 'a part that waits holds the reminder of the whole invoice');
select is(pg_temp.give_up('d'), 'ERR DKI17 {"waiting_cents": 3000}', 'nor while a further one waits');
select is(pg_temp.answer('d', 'invoice_payment', false) || ' ' || pg_temp.give_up('d'), 'ok asked', 'once it is decided, giving up is asked for');
select is(pg_temp.pay('d', 2000), 'ok', 'a payment that comes in now is taken');
select is(pg_temp.answer('d', 'invoice_writeoff', true), 'ERR DKI17 {"waiting_cents": 2000}', '... and giving up is not approved before it is decided');
select is(pg_temp.answer('d', 'invoice_payment', true) || ' ' || pg_temp.answer('d', 'invoice_writeoff', true), 'ok ok', 'the payment first, then the rest');
select is(pg_temp.balance('d'), '10000 6000 0 4000 0 0 | 0 0 EUR', '60.00 paid, 40.00 given up');
select is((select writeoff_cents::int from public.invoice_matches where invoice_id = pg_temp.inv('d')), 4000, '... which is what the books write off');

-- a record of before, where the rest was given up while a payment waited: nothing is rewritten and the payment can still be approved
do $s$ begin
  perform pg_temp.approvals(false); perform pg_temp.sale('f'); perform pg_temp.pay('f', 4000); perform pg_temp.approvals(true); perform pg_temp.pay('f', 5000);
end $s$;
alter table public.invoice_matches disable trigger invoice_match_writeoff_amount;
update public.invoice_matches set writeoff_at = now(), writeoff_cents = 1000 where invoice_id = pg_temp.inv('f');
alter table public.invoice_matches enable trigger invoice_match_writeoff_amount;
select is(pg_temp.balance('f'), '10000 4000 0 1000 5000 0 | 0 0 EUR', 'given up is what neither was paid nor waits');
select is(pg_temp.ordered('f'), 'partly 4000 5000 1000', 'the order waits for the 50.00');
select is(pg_temp.answer('f', 'invoice_payment', true), 'ok', 'the payment is approved');
select is(pg_temp.balance('f'), '10000 9000 0 1000 0 0 | 0 0 EUR', '... and counts');

-- ── more than the invoice, two credit notes, a cancelled invoice ─────────
do $s$ begin perform pg_temp.sale('g'); end $s$;
select is(pg_temp.pay('g', 15000, 'over_credit_note'), 'ok', '150.00 come in for 100.00, the 50.00 are kept as a credit');
select is(pg_temp.balance('g'), '10000 0 0 0 15000 0 | 0 0 EUR', 'waiting it is 150.00, and no figure is below zero');
select is(pg_temp.reminder('g'), 'overdue pending_payment 10000 15000 none', '100.00 are what was not paid');
select is(pg_temp.answer('g', 'invoice_payment', true), 'ok', 'approved');
select is(pg_temp.balance('g') || ' ' || pg_temp.ordered('g'), '10000 10000 0 0 0 0 | 0 0 EUR paid 10000 0 0', 'the invoice took its 100.00');
do $s$ begin
  perform pg_temp.approvals(false); perform pg_temp.sale('h'); perform pg_temp.pay('h', 15000, 'over_forced');
  perform pg_temp.sale('j'); perform pg_temp.pay('j', 10000, 'exact');
  perform pg_temp.credit('j', '0.3', 'nj'); perform pg_temp.credit('j', '0.2', 'nk');
  perform pg_temp.sale('v');
end $s$;
select is(pg_temp.balance('h') || ' ' || pg_temp.ordered('h'), '10000 15000 0 0 0 0 | 0 0 EUR paid 10000 0 0', 'an overpayment that was accepted is more paid than asked');
select is(pg_temp.balance('j'), '5000 10000 5000 0 0 0 | 0 0 EUR', 'two credit notes lower the invoice, 50.00 too much are here');
select is(pg_temp.listed('nj') || ', ' || pg_temp.listed('nk'), 'refund_due 3000 0 0, refund_due 2000 0 0', 'each is listed with its own part');
do $s$ begin perform pg_temp.pay_back('nj', 1000); end $s$;
select is(pg_temp.listed('nj') || ', ' || pg_temp.listed('nk') || ', ' || pg_temp.balance('j'), 'refund_due 2000 0 0, refund_due 2000 0 0, 5000 9000 5000 0 0 0 | 0 0 EUR',
  'a part paid back on one leaves the other alone');
do $s$ begin perform pg_temp.must(pg_temp.as_user(1, format('select public.void_invoice(%L)::text', pg_temp.inv('v')))); end $s$;
select is(pg_temp.balance('v') || ' ' || pg_temp.ordered('v') || ' ' || pg_temp.listed('v'), '10000 0 0 0 0 0 | 0 0 EUR void 0 0 0 not listed', 'a cancelled invoice asks for nothing');

-- ── two currencies ───────────────────────────────────────────────────────
create function pg_temp.bare(k text, p_cents int, p_currency text, p_of text default null) returns void language sql as $$
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, credit_of_invoice_id)
  values (pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'X-' || k, 'Bare', '[]'::jsonb, p_cents, p_currency, 'Customer', 'One balance', 'Owner', 'sig', case when p_of is not null then pg_temp.inv(p_of) end);
  select set_config('ob.i' || k, (select id::text from public.invoices where workspace_id = pg_temp.u(101) and number = 'X-' || k), false)
$$;
do $s$ begin perform pg_temp.bare('u', 5000, 'USD'); perform pg_temp.sale('w'); perform pg_temp.bare('nu', -3000, 'USD', 'w'); end $s$;
select is(pg_temp.balance('u') || ' ' || pg_temp.listed('u') || ' ' || pg_temp.summed('USD'), '5000 0 0 0 0 5000 | 0 0 USD to_collect 5000 0 0 5000 0 5000 | 0 0', 'each currency has its own row');
select is(pg_temp.balance('w') || ' ' || pg_temp.reminder('w'), '10000 0 0 0 0 10000 | 0 0 EUR overdue mixed_currency 10000 0 none', 'a credit note in another currency lowers nothing and holds the reminder');

-- ── a deposit whose rest was given up ────────────────────────────────────
create function pg_temp.deposit_of_quote() returns jsonb language sql as $$
  select public.quote_deposit_json(current_setting('ob.q')::uuid)
$$;
do $s$
declare v text; v_lines jsonb := jsonb_build_array(jsonb_build_object('line_id', pg_temp.u(401), 'description', 'Work', 'quantity', '1', 'unit_price', '80', 'vat_rate_id', pg_temp.u(301),
  'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87')));
begin
  v := pg_temp.must(pg_temp.as_user(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(203), 'B', 'PO', '', v_lines)))::jsonb ->> 'quote_id';
  perform set_config('ob.q', v, false);
  perform pg_temp.must(pg_temp.as_user(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v)));
  perform pg_temp.must(pg_temp.as_user(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, %L, pg_temp.today(), %L, %L)::text', pg_temp.u(101), v, 'accepted', 'email', 'mail')));
  perform set_config('ob.iq', pg_temp.must(pg_temp.as_user(1, format('select public.issue_quote_deposit_v1(%L, %L, %L, %L)::text', pg_temp.u(101), v,
    pg_temp.must(pg_temp.as_user(1, format('select public.prepare_quote_deposit_v1(%L, %L, null, 5000, pg_temp.today())::text', pg_temp.u(101), v)))::jsonb ->> 'draft_revision', gen_random_uuid())))::jsonb ->> 'invoice_id', false);
  perform pg_temp.pay('q', 2000);
end $s$;
select is(pg_temp.deposit_of_quote() ->> 'state', 'partly', 'a deposit of 50.00 of which 20.00 were paid');
select is(pg_temp.as_user(1, format('select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30) #>> %L', pg_temp.u(101), current_setting('ob.q'), '{preview,missing,0}')),
  'deposit_unpaid', '... holds the final invoice');
do $s$ begin perform pg_temp.approvals(true); perform pg_temp.pay('q', 1000); end $s$;
select is(pg_temp.deposit_of_quote() ->> 'state', 'partly', 'a part that waits and does not cover the rest leaves it so');
do $s$ begin perform pg_temp.answer('q', 'invoice_payment', false); perform pg_temp.pay('q', 3000, 'exact'); end $s$;
select is(pg_temp.deposit_of_quote() ->> 'state', 'awaiting_approval', 'one that covers it awaits its approval');
do $s$ begin perform pg_temp.answer('q', 'invoice_payment', false); perform pg_temp.give_up('q'); perform pg_temp.answer('q', 'invoice_writeoff', true); end $s$;
select is((select concat_ws(' ', d ->> 'state', d ->> 'due_minor', d ->> 'given_up_minor', coalesce(d ->> 'paid_on', 'no day')) from (select pg_temp.deposit_of_quote() d) x),
  'given_up 0 3000 no day', 'its rest given up, it says so: neither paid nor awaiting');
select is(pg_temp.as_user(1, format('select concat_ws(%L, p #> %L, p #>> %L) from public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30) p',
  ' ', '{preview,missing}', '{preview,preview,total_cents}', pg_temp.u(101), current_setting('ob.q'))), '[] 5000', 'the final invoice takes the whole deposit of 50.00 off and asks for the other 50.00');

-- the same on an order
do $s$
declare v_o text; v jsonb;
begin
  v_o := pg_temp.must(pg_temp.as_user(1, format($q$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-z', 'Work', %L::jsonb)::text$q$,
    pg_temp.u(101), pg_temp.u(203), jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1', 'unit_price', '80', 'vat_rate_id', pg_temp.u(301),
      'basis', 'net', 'supply', 'general', 'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))))::jsonb ->> 'order_id';
  perform set_config('ob.oz', v_o, false);
  perform pg_temp.must(pg_temp.as_user(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o)));
  v := pg_temp.must(pg_temp.as_user(1, format('select public.prepare_order_deposit_v1(%L, %L, null, 5000, %L)::text', pg_temp.u(101), v_o, pg_temp.today() + 10)))::jsonb;
  perform set_config('ob.iz', pg_temp.must(pg_temp.as_user(1, format('select public.issue_order_deposit_v1(%L, %L, %s, %L, null)::text', pg_temp.u(101), v_o, v ->> 'draft_revision', gen_random_uuid())))::jsonb ->> 'invoice_id', false);
  perform pg_temp.approvals(false); perform pg_temp.pay('z', 2000);
end $s$;
create function pg_temp.order_z() returns public.customer_orders language sql as $$ select o from public.customer_orders o where o.id = current_setting('ob.oz')::uuid $$;
select throws_ok('select public.order_deposit_unpaid_refused(pg_temp.order_z())', 'DKQ23', null, 'a deposit that is still collected holds the order''s money');
do $s$ begin perform pg_temp.give_up('z'); perform pg_temp.answer('z', 'invoice_writeoff', true); end $s$;
select lives_ok('select public.order_deposit_unpaid_refused(pg_temp.order_z())', 'its rest given up, it holds nothing');
select is((select concat_ws(' ', d ->> 'amount_minor', d ->> 'due_minor', d ->> 'given_up_minor') from jsonb_array_elements(public.order_deposits_json(pg_temp.order_z()) -> 'deposits') d),
  '5000 0 3000', 'the order names what was given up of it');
select is(public.customer_order_prepaid_minor(pg_temp.order_z())::int, 5000, 'the final invoice takes the whole deposit off, so only the other 50.00 can still be asked in advance');

-- ── a project counts what was given up as not paid ───────────────────────
do $s$
declare v_p uuid := pg_temp.u(601);
begin
  insert into public.freelance_projects (id, workspace_id, customer, title, starts) values (v_p, pg_temp.u(101), pg_temp.u(203), 'Project', pg_temp.today());
  update public.customer_orders set project_id = v_p, order_type = 'project' where id = current_setting('ob.ob')::uuid;
end $s$;
select is(public.project_overview(pg_temp.u(101), pg_temp.u(601)) ->> 'unpaid', '6000', 'the 60.00 given up stay unpaid in the project');

select is((select d ->> 'state' from jsonb_array_elements(public.project_documents(pg_temp.u(101), pg_temp.u(601)) -> 'documents') d where d ->> 'id' = pg_temp.inv('b')::text),
  'given_up', 'the list of the project says so of its invoice, as the order does');
-- every state of an order's invoice is said by both in the same word: open, a part paid, paid whole
create function pg_temp.same_word() returns text language sql as $f$
  -- the project is asked once and by its name: asked order by order, an order without a project could come first
  select string_agg(distinct coalesce(d ->> 'state', '-') || ' ' || (public.customer_order_payment(o) ->> 'state'), ', ')
    from jsonb_array_elements(public.project_documents(pg_temp.u(101), pg_temp.u(601)) -> 'documents') d
    join public.customer_order_invoicings i on i.invoice_id::text = d ->> 'id'
    join public.customer_orders o on o.id = i.order_id
   where d ->> 'state' <> public.customer_order_payment(o) ->> 'state'
$f$;
update public.customer_orders o set project_id = pg_temp.u(601), order_type = 'project'
 where o.workspace_id = pg_temp.u(101) and exists (select 1 from public.customer_order_invoicings i where i.order_id = o.id);
select is(pg_temp.same_word(), null, 'and of the invoice of every other order it says the word of that order');

-- ── the list and the overview agree ──────────────────────────────────────
select is((select string_agg(c || ' ' || pg_temp.figure(c), ', ' order by c) from unnest(array['EUR', 'USD']) c),
  (select string_agg(c || ' ' || (select sum(r.still_due_cents + r.awaiting_cents)::text from public.business_receivable_rows(pg_temp.u(101)) r where r.currency = c and r.total_cents >= 0), ', ' order by c)
     from unnest(array['EUR', 'USD']) c), 'what customers owe is the sum of the list, currency by currency');
select ok(not has_function_privilege('authenticated', 'public.invoice_balance(uuid)', 'execute') and not has_function_privilege('anon', 'public.invoice_balance(uuid)', 'execute'),
  'nobody asks the balance itself: who shows it checks the right first');

-- ── many invoices at once ────────────────────────────────────────────────
select is((select count(*)::int from public.invoice_balances((select array_agg(i.id) from public.invoices i where i.workspace_id = pg_temp.u(101)))),
  (select count(*)::int from public.invoices i where i.workspace_id = pg_temp.u(101)), 'asked for many invoices, it answers once for each');
select is((select count(*)::int from public.invoices i
             join public.invoice_balances((select array_agg(x.id) from public.invoices x where x.workspace_id = pg_temp.u(101))) m on m.invoice_id = i.id
             cross join lateral public.invoice_balance(i.id) b
            where i.workspace_id = pg_temp.u(101)
              and (m.total, m.paid, m.credited, m.given_up, m.waiting, m.to_collect, m.to_pay_back, m.payout_waiting, m.currency)
                  is distinct from (b.total, b.paid, b.credited, b.given_up, b.waiting, b.to_collect, b.to_pay_back, b.payout_waiting, b.currency)),
  0, 'and says of each what the balance of that one invoice says');
select is((select count(*)::int from public.invoice_balances(array[pg_temp.inv('b'), pg_temp.inv('b'), null, pg_temp.u(999)])), 1,
  'an invoice named twice is one line, an unknown one none');
select is((select count(*)::int from public.invoice_balances(null)), 0, 'asked for none, it says nothing');
select ok(not has_function_privilege('authenticated', 'public.invoice_balances(uuid[])', 'execute') and not has_function_privilege('anon', 'public.invoice_balances(uuid[])', 'execute'),
  'nor does anybody ask for many of them: who shows them checks the right first');

select * from finish();
rollback;
