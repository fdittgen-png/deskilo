-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- An invoice has one amount due and a credit note one amount to pay back. An invoice of 3,736.80 with 2,000.00 paid and a
-- credit note of 177.60 is due 1,559.20 to every reader: the bank's split, a payment link, a declared payment, the till,
-- the reminders and the receivables. Nothing is to be paid back on its credit note, a payout is refused (DKI11) and
-- 1,559.20 settles it. The older figure is refused everywhere, and an app of the last release that calls the right amount
-- a part of it settles the invoice all the same. Then: an unpaid, a partly paid and a paid invoice, two credit notes (the
-- newest is paid back first), a cancelled one, one without an invoice, a payout already made in full, a payment whose
-- excess was kept as a credit, and payments and payouts that await their approval. A customer's statement and account say
-- the balance that is owed: a settled invoice keeps what its payments did not cover beside the credit note that covers it.
-- A credit note cancelled after the lowered amount was paid leaves the rest to be collected. Rolled back.
begin;
select plan(82);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- one key of a command's answer, or the refusal itself
create or replace function pg_temp.key(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.pay(p_user int, p_ws int, p_req int, p_session uuid, p_invoice uuid, p_amount bigint, p_tenders text default null)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, %s, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_session, p_invoice, p_amount,
    coalesce(p_tenders, format('[{"kind": "cash", "amount_minor": %s}]', p_amount))))
$f$;
create or replace function pg_temp.till(p_req int, p_name text) returns text language sql as $f$
  select pg_temp.key(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_name)), 'till_id')
$f$;
create or replace function pg_temp.sopen(p_req int, p_till uuid, p_float bigint) returns text language sql as $f$
  select pg_temp.key(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, %s, null::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_till, p_float)), 'session_id')
$f$;
-- the customer the documents below are for: member 203, or the one t.payer names
create or replace function pg_temp.payer() returns uuid language sql stable as $f$
  select pg_temp.u(coalesce(nullif(current_setting('t.payer', true), ''), '203')::int)
$f$;
-- invoice p_n of the payer; a credit note is negative and names what it credits; p_days sets the later one later
create or replace function pg_temp.inv(p_n int, p_cents int, p_credits int default null, p_days int default 0, p_void boolean default false)
returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, kind, source, service_date, due_on, issued_at,
                               credit_of_invoice_id, voided_at)
  select pg_temp.u(p_n), w.id, pg_temp.payer(), pg_temp.u(201), 'N-' || p_n, 'Course', '[]'::jsonb, p_cents, 'EUR', 'Payer', 'One amount',
         'Owner', 'sig', null, 'full', 'standalone', public.workspace_today(w.id) - 20, public.workspace_today(w.id) + 10,
         now() - make_interval(days => 20 - p_days), case when p_credits is not null then pg_temp.u(p_credits) end,
         case when p_void then now() end
    from public.workspaces w where w.id = pg_temp.u(101)
$f$;
-- the owner matches a new payment of p_cents to invoice p_n: what was recorded, or the refusal
create or replace function pg_temp.paid(p_n int, p_cents int, p_resolution text default 'exact') returns text language plpgsql as $f$
declare v_ledger uuid; v text;
begin
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  select w.id, pg_temp.payer(), 'credit', 'payment', p_cents, 'Transfer', to_char(public.workspace_today(w.id), 'YYYY-MM'), public.workspace_today(w.id)
    from public.workspaces w where w.id = pg_temp.u(101)
  returning id into v_ledger;
  v := pg_temp.run_as(pg_temp.u(1), format('select public.match_invoice(%L, %L, %L, %L)::text', pg_temp.u(p_n), v_ledger, p_resolution, 'note'));
  if v like 'ERR%' then return v; end if;
  return (select m.paid_cents || ' ' || m.resolution || ' ' || m.status from public.invoice_matches m where m.invoice_id = pg_temp.u(p_n));
end
$f$;
-- the owner pays credit note p_n out: what was recorded, or the refusal
create or replace function pg_temp.payout(p_n int) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(pg_temp.u(1), format('select public.settle_credit_invoice(%L, %L)::text', pg_temp.u(p_n), 'back'));
begin
  if v like 'ERR%' then return v; end if;
  return (select m.paid_cents || ' ' || m.resolution || ' ' || m.status || ', booked ' || coalesce(le.amount_cents || ' ' || le.category, 'nothing')
            from public.invoice_matches m left join public.ledger_entries le on le.id = m.credit_ledger_id where m.invoice_id = pg_temp.u(p_n));
end
$f$;
-- due on invoice p_n / to pay back on each credit note named
create or replace function pg_temp.says(p_n int, variadic p_notes int[]) returns text language sql as $f$
  select public.invoice_still_due_cents(pg_temp.u(p_n)) || ' / '
         || (select string_agg(public.credit_note_refund_due_cents(pg_temp.u(x))::text, ' ' order by o) from unnest(p_notes) with ordinality t(x, o))
$f$;
-- what the receivables list of the documents named: number, amount and list, or nothing
create or replace function pg_temp.listed(variadic p_ns int[]) returns text language sql as $f$
  select coalesce(string_agg(r.number || ' ' || r.still_due_cents || ' ' || r.bucket, ', ' order by r.number), 'nothing')
    from public.business_receivable_rows(pg_temp.u(101)) r where r.id in (select pg_temp.u(x) from unnest(p_ns) x)
$f$;
-- the payer's balance: on the statement (what they owe) / in the account (what they are owed)
create or replace function pg_temp.net() returns text language sql as $f$
  select coalesce((select sum(s.amount_cents) from public.customer_statement_items(pg_temp.u(101), pg_temp.payer(), now() + interval '1 hour') s), 0)
         || ' / ' || (pg_temp.run_as(pg_temp.u(1), format('select public.member_account(%L)::text', pg_temp.payer()))::jsonb ->> 'net_position_cents')
$f$;
-- the lines of the payer's statement before p_cutoff: number, what is left, state, and whether credit notes cover it
create or replace function pg_temp.lines(p_cutoff timestamptz default now() + interval '1 hour') returns text language sql as $f$
  select coalesce(string_agg(case when s.kind = 'credit' then 'credit ' || (s.line ->> 'left_cents')
                                  else concat_ws(' ', s.line ->> 'number', s.line ->> 'still_due_cents', s.line ->> 'state',
                                                 case when (s.line ->> 'credited')::boolean then 'credited' end) end,
                             ', ' order by s.kind desc, s.sort_key), 'nothing')
    from public.customer_statement_items(pg_temp.u(101), pg_temp.payer(), p_cutoff) s
$f$;
-- the payer's account: open invoices in total, refunds and credit
create or replace function pg_temp.account() returns text language sql as $f$
  select concat_ws(' ', a ->> 'open_total_cents', a ->> 'refunds_due_cents', a ->> 'credit_cents')
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.member_account(%L)::text', pg_temp.payer()))::jsonb as a) x
$f$;
-- why invoice p_n takes no payment, or open
create or replace function pg_temp.closed(p_n int) returns text language sql as $f$
  select coalesce(public.invoice_match_blocker(pg_temp.u(p_n)), 'open')
$f$;
-- what the reminders would ask for
create or replace function pg_temp.collectible(p_n int) returns text language sql as $f$
  select public.invoice_dunning_state_core(pg_temp.u(p_n), now()) ->> 'collectible_cents'
$f$;
-- invoice 300 + p_n of 3,736.80 with 2,000.00 paid and credit note 400 + p_n of 177.60
create or replace function pg_temp.order_with_advance(p_n int) returns void language plpgsql as $f$
begin
  perform pg_temp.inv(300 + p_n, 373680);
  if pg_temp.paid(300 + p_n, 200000, 'under_accepted') is distinct from '200000 under_accepted confirmed' then
    raise exception 'fixture: the advance of % is not recorded', p_n;
  end if;
  perform pg_temp.inv(400 + p_n, -17760, 300 + p_n, 5);
end
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'one-due-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 8) n;
-- Spain: a receipt is issued without a fiscal chain, so the till takes an invoice's payment
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'One amount', 'ES', 'EUR', 'Europe/Madrid', pg_temp.u(1), 'vat_registered',
   '{"moneyTab": true, "services": true, "invoicing": true, "standaloneInvoicing": true, "onlinePayments": true, "bankImport": true,
     "dunning": true, "paymentReminders": true, "counterReceipts": true, "counterTillSessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
-- the customers whose statements are read, one per case
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), false, false, 'active' from generate_series(4, 8) n;
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
-- no rule holds a payment, until the last part adds one
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── 3,736.80 less a credit note of 177.60 less 2,000.00 paid ──
select pg_temp.order_with_advance(n) from generate_series(1, 6) n;
select is(pg_temp.says(301, 401),
          '155920 / 0', '1,559.20 is due, and nothing is to be paid back');
select is(pg_temp.listed(301, 401),
          'N-301 155920 to_collect', 'the receivables list the invoice with what is due and leave the credit note out');
select is(pg_temp.collectible(301),
          '155920', 'the reminders ask for it');
select is(pg_temp.payout(401),
          'ERR DKI11', 'a payout of the credit note is refused');
select is(pg_temp.run_as(pg_temp.u(1), format('select public.request_refund(%L)::text', pg_temp.u(401))),
          'ERR DKI11', 'and so is asking for one');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.u(101) and category = 'refund')
          + (select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'refund'),
          0, 'neither writes anything');
select is(pg_temp.paid(301, 173680),
          'ERR DK409', '1,736.80, what a reading without the credit note asks for, does not match');
select is(pg_temp.paid(301, 155920),
          '355920 exact confirmed', '1,559.20 settles the invoice');
select is(pg_temp.says(301, 401) || ', ' || pg_temp.listed(301, 401) || ', ' || pg_temp.collectible(301),
          '0 / 0, nothing, 0', 'then nothing is due, to be paid back, listed or asked for');
select is(pg_temp.payout(401),
          'ERR DKI11', 'and the credit note is still not paid out');

-- ── an app of the last release leaves the credit note out of what it shows ──
select is(pg_temp.paid(302, 155920, 'under_accepted'),
          '355920 exact confirmed', 'what it sends as a part is recorded as the payment that settles the invoice');
select pg_temp.inv(330, 5000);
select is(pg_temp.paid(330, 5000, 'under_accepted'),
          'ERR DK409', 'without a credit note the whole amount is no part');

-- ── a payment link, as the payer ──
create or replace function pg_temp.link(p_req int, p_cents int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(3), format('select status from public.open_standalone_payment_intent_v1(%L, %L, %L, %s, %L, %L, array[%L]::uuid[])',
    pg_temp.u(101), pg_temp.u(203), 'stripe', p_cents, 'EUR', pg_temp.u(p_req), pg_temp.u(303)))
$f$;
select is(pg_temp.link(9001, 173680),
          'ERR DKC07', 'a payment of the older amount is not opened');
select is(pg_temp.link(9002, 155920),
          'created', 'one of 1,559.20 is');
select is((select public.payment_claim_charge_state(p) from public.payment_intents p where p.request_id = pg_temp.u(9002)),
          'ready', 'and can be charged');
select public.settle_online_payment('stripe', (select order_id from public.payment_intents where request_id = pg_temp.u(9002)), 'cap-one-due', 155920);
select is((select m.paid_cents || ' ' || m.resolution from public.invoice_matches m where m.invoice_id = pg_temp.u(303)),
          '355920 exact', 'its capture settles the invoice');

-- ── a declared payment, as the payer ──
create or replace function pg_temp.declared(p_req int, p_cents int) returns text language sql as $f$
  select left(pg_temp.run_as(pg_temp.u(3), format('select public.record_standalone_payment_v1(%L, %L, %s, %L, %L, %L, array[%L]::uuid[], %L)::text',
    pg_temp.u(101), pg_temp.u(203), p_cents, 'transfer', 'bank_transfer', public.workspace_today(pg_temp.u(101)), pg_temp.u(304), pg_temp.u(p_req))), 9)
$f$;
select is(pg_temp.declared(9003, 173680),
          'ERR DKC07', 'the older amount is not declared');
select pg_temp.declared(9004, 155920);
select is((select e.payload ->> 'amount_cents' from public.events e where e.workspace_id = pg_temp.u(101) and e.type = 'payment'
            and e.payload ->> 'request_id' = pg_temp.u(9004)::text),
          '155920', '1,559.20 is');

-- ── at the till ──
select set_config('t.till', pg_temp.till(9005, 'Till 1'), false);
select set_config('t.s', pg_temp.sopen(9006, current_setting('t.till')::uuid, 10000), false);
select is(pg_temp.pay(1, 101, 9007, current_setting('t.s')::uuid, pg_temp.u(305), 155921),
          'ERR DKL19 {"due_minor": 155920}', 'one cent more is above what is due');
select is(pg_temp.key(pg_temp.pay(1, 101, 9008, current_setting('t.s')::uuid, pg_temp.u(305), 155920), 'due_after_minor'),
          '0', '1,559.20 leaves nothing due');

-- ── a bank receipt ──
insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(601), pg_temp.u(101), 'camt053', 'ES9121000418450200051332', 'EUR', repeat('d', 64), '2026-10-01', '2026-10-31');
insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                         transaction_id, reference, line_hash)
values (pg_temp.u(602), pg_temp.u(601), pg_temp.u(101), 'ES9121000418450200051332', 1, '2026-10-21', '2026-10-21', 155920, 'EUR', 'OD1', 'RF1', repeat('6', 64));
create or replace function pg_temp.split(p_req int, p_seen int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.allocate_bank_line_v1(%L, %L::jsonb, %L, %L)::text', pg_temp.u(602),
    jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.u(306), 'amount_cents', 155920, 'due_cents', p_seen)), '', pg_temp.u(p_req)))
$f$;
select is((select left(x.v, 9) || ' ' || (substr(x.v, 11)::jsonb ->> 'due_cents') from (select pg_temp.split(9009, 173680) as v) x),
          'ERR DK409 155920', 'a split that saw the older amount is refused with the amount due now');
select is(pg_temp.key(pg_temp.split(9010, 155920), 'status'),
          'matched', 'the receipt is given to the invoice');
select is((select m.paid_cents || ' ' || m.resolution from public.invoice_matches m where m.invoice_id = pg_temp.u(306)),
          '355920 exact', 'and settles it');
select is(pg_temp.says(306, 406),
          '0 / 0', 'nothing is due or to be paid back after it');

-- ── unpaid ──
select pg_temp.inv(310, 10000), pg_temp.inv(410, -3000, 310, 1);
select is(pg_temp.says(310, 410),
          '7000 / 0', 'the credit note lowers what is due and is not paid out');
select is(pg_temp.paid(310, 7000),
          '7000 exact confirmed', 'a first payment is measured against what is due');
select pg_temp.inv(311, 10000), pg_temp.inv(411, -10000, 311, 1);
select is(pg_temp.says(311, 411) || ', ' || pg_temp.listed(311, 411),
          '0 / 0, nothing', 'an unpaid invoice credited in full and its credit note are both closed');
select is(pg_temp.paid(311, 100),
          'ERR DKI06', 'and it takes no payment');

-- ── partly paid, the credit note above what is left ──
select pg_temp.inv(312, 10000);
select is(pg_temp.paid(312, 9000, 'under_accepted'),
          '9000 under_accepted confirmed', '90.00 of 100.00 are paid');
select pg_temp.inv(412, -3000, 312, 1);
select is(pg_temp.says(312, 412),
          '0 / 2000', 'a credit note of 30.00 closes the 10.00 left and gives 20.00 back');
select is(pg_temp.listed(312, 412),
          'N-412 2000 refund_due', 'the receivables say 20.00, not 30.00');
select is(pg_temp.payout(412),
          '2000 refunded confirmed, booked 2000 refund', 'the payout pays 20.00');
select is(pg_temp.says(312, 412) || ', ' || pg_temp.listed(312, 412) || ', ' || pg_temp.collectible(312),
          '0 / 0, nothing, 0', 'what was paid back is due on neither side again');
select is(pg_temp.payout(412),
          'ERR DKI06', 'a second payout is refused');

-- ── paid, and two credit notes ──
select pg_temp.inv(313, 10000);
select is(pg_temp.paid(313, 10000),
          '10000 exact confirmed', '100.00 are paid');
select pg_temp.inv(413, -3000, 313, 1);
select is(pg_temp.says(313, 413),
          '0 / 3000', 'a credit note of a paid invoice is paid back whole');
select pg_temp.inv(314, 10000), pg_temp.paid(314, 9000, 'under_accepted'), pg_temp.inv(414, -2000, 314, 1), pg_temp.inv(415, -2500, 314, 2);
select is(pg_temp.says(314, 414, 415),
          '0 / 1000 2500', 'of 35.00 to pay back the newest credit note takes its 25.00 first, the older one the rest');
select is(pg_temp.payout(414),
          '1000 refunded confirmed, booked 1000 refund', 'the older one is paid out');
select is(pg_temp.says(314, 414, 415),
          '0 / 0 2500', 'which leaves the newest its 25.00');
select is(pg_temp.payout(415),
          '2500 refunded confirmed, booked 2500 refund', 'and it is paid out');
select is(pg_temp.says(314, 414, 415),
          '0 / 0 0', 'then nothing is left');

-- ── cancelled, without an invoice, and paid out in full before ──
select pg_temp.inv(316, 10000), pg_temp.inv(416, -3000, 316, 1, true);
select is(pg_temp.says(316, 416) || ', ' || pg_temp.payout(416),
          '10000 / 0, ERR DKI03', 'a cancelled credit note lowers nothing and is not paid out');
select pg_temp.inv(417, -1500);
select is(public.credit_note_refund_due_cents(pg_temp.u(417))::int,
          1500, 'a credit note that names no invoice is paid back whole');
select is(pg_temp.payout(417),
          '1500 refunded confirmed, booked 1500 refund', 'and its payout says so');
select is(public.credit_note_refund_due_cents(pg_temp.u(316)) || ', ' || pg_temp.payout(316),
          '0, ERR DKB02', 'an invoice is no credit note');
select pg_temp.inv(318, 10000), pg_temp.inv(418, -3000, 318, 1);
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, note, by_name)
values (pg_temp.u(101), pg_temp.u(418), 3000, 'refunded', 'confirmed', '', 'Owner');
select is(pg_temp.says(318, 418) || ', ' || pg_temp.collectible(318),
          '10000 / 0, 10000', 'a credit note paid out while its invoice was unpaid leaves the invoice due whole');
select is(pg_temp.paid(318, 10000),
          '10000 exact confirmed', 'the invoice is then paid');
select is(pg_temp.says(318, 418),
          '0 / 0', 'and the payout is not made twice');

-- ── a payment above what is due, the excess kept as a credit ──
select pg_temp.inv(319, 10000), pg_temp.inv(419, -3000, 319, 1);
select is(pg_temp.paid(319, 9000, 'over_credit_note'),
          '9000 over_credit_note confirmed', '90.00 are paid on 70.00 due');
select is(pg_temp.says(319, 419) || ', ' || pg_temp.payout(419),
          '0 / 0, ERR DKI11', 'the 20.00 kept as a credit are not paid back too');
select pg_temp.inv(320, 2000);
select pg_temp.run_as(pg_temp.u(1), format('select public.match_invoice(%L, %L, %L)::text', pg_temp.u(320),
  (select credit_ledger_id from public.invoice_matches where invoice_id = pg_temp.u(319)), 'exact'));
select is((select m.paid_cents || ' ' || m.resolution from public.invoice_matches m where m.invoice_id = pg_temp.u(320)),
          '2000 exact', 'the credit pays another invoice');
select set_config('t.recorded', pg_temp.run_as(pg_temp.u(1), format('select public.workspace_recorded_payments_v1(%L, %L, %L)::text',
  pg_temp.u(101), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)))), false);
select is((select string_agg((x ->> 'invoice_number') || ' ' || (x ->> 'amount_minor'), ', ' order by x ->> 'invoice_number')
             from jsonb_array_elements(current_setting('t.recorded')::jsonb -> 'items') x
            where x ->> 'invoice_id' in (pg_temp.u(319)::text, pg_temp.u(320)::text)),
          'N-319 9000', 'the recorded payments name the 90.00 that came in and not the credit made from it');

-- ── the customer's statement and account ──
select set_config('t.payer', '204', false);
select pg_temp.inv(504, 373680), pg_temp.inv(554, -17760, 504, 1);
select is(pg_temp.net() || ', ' || pg_temp.lines(),
          '355920 / -355920, N-504 373680 open, N-554 -17760 credit_note', '3,736.80 with a credit note of 177.60: 3,559.20 is owed');
select is(pg_temp.paid(504, 355920),
          '355920 exact confirmed', 'which settles it');
select is(pg_temp.net(),
          '0 / 0', 'and nothing is owed on either side');
select is(pg_temp.lines(),
          'N-504 17760 partly_paid credited, N-554 -17760 credit_note', 'the invoice keeps the 177.60 its credit note covers');
select is(pg_temp.account(),
          '17760 17760 0', 'and so it does in the account');
select is(pg_temp.lines(now() - interval '1 day'),
          'N-504 373680 open, N-554 -17760 credit_note', 'the statement of the day before does not know the payment');

select set_config('t.payer', '205', false);
select pg_temp.inv(505, 10000), pg_temp.inv(555, -3000, 505, 1);
select is(pg_temp.paid(505, 9000, 'over_credit_note'),
          '9000 over_credit_note confirmed', '90.00 on 70.00 due, the excess kept as a credit');
select is(pg_temp.net() || ', ' || pg_temp.account(),
          '-2000 / 2000, 3000 3000 2000', 'the 20.00 are the customer''s, once');
select is(pg_temp.lines(),
          'N-505 3000 partly_paid credited, N-555 -3000 credit_note, credit 2000', 'as a credit, not on the invoice');

select set_config('t.payer', '206', false);
select pg_temp.inv(506, 10000);
select is(pg_temp.paid(506, 10000) || ', ' || pg_temp.lines() || ', ' || pg_temp.net() || ', ' || pg_temp.account(),
          '10000 exact confirmed, nothing, 0 / 0, 0 0 0', 'a settled invoice without a credit note is on neither');

select set_config('t.payer', '207', false);
select pg_temp.inv(507, 10000), pg_temp.paid(507, 9000, 'under_accepted'), pg_temp.inv(557, -3000, 507, 1);
select is(pg_temp.net() || ', ' || pg_temp.lines(),
          '-2000 / 2000, N-507 1000 partly_paid credited, N-557 -3000 credit_note', '20.00 of a credit note of 30.00 are to be paid back');
select is(pg_temp.payout(557),
          '2000 refunded confirmed, booked 2000 refund', 'they are');
select is(pg_temp.net() || ', ' || pg_temp.lines() || ', ' || pg_temp.account(),
          '0 / 0, N-507 1000 partly_paid credited, N-557 -1000 credit_note, 1000 1000 0', 'and nothing is owed: the 10.00 that closed the invoice stay on both');

-- ── a credit note cancelled after the lowered amount was paid ──
select set_config('t.payer', '208', false);
select pg_temp.inv(508, 10000), pg_temp.inv(558, -3000, 508, 1);
select is(pg_temp.paid(508, 7000),
          '7000 exact confirmed', '70.00 settle the invoice');
select is(pg_temp.closed(508),
          'matched', 'which takes no more');
select pg_temp.run_as(pg_temp.u(1), format('select public.void_invoice(%L)::text', pg_temp.u(558)));
select is(pg_temp.says(508, 558) || ', ' || pg_temp.net() || ', ' || pg_temp.lines() || ', ' || pg_temp.collectible(508),
          '3000 / 0, 3000 / -3000, N-508 3000 partly_paid, 3000', 'the credit note cancelled, its 30.00 are due again and asked for');
select is(pg_temp.paid(508, 3000) || ', ' || pg_temp.net(),
          '10000 exact confirmed, 0 / 0', 'and are collected');
select pg_temp.inv(509, 10000), pg_temp.paid(509, 12000, 'over_forced'), pg_temp.inv(510, 10000), pg_temp.paid(510, 9000, 'under_accepted');
update public.invoice_matches set writeoff_at = now() where invoice_id = pg_temp.u(510);
select is(pg_temp.closed(509) || ' ' || pg_temp.closed(510),
          'matched matched', 'an intended overpayment and a remainder written off stay closed');
select set_config('t.payer', '', false);

-- ── what awaits its approval ──
insert into public.validation_policies (workspace_id, event_type, required_count)
values (pg_temp.u(101), 'invoice_payment', 1);
select pg_temp.inv(321, 10000), pg_temp.inv(421, -3000, 321, 1);
select is(pg_temp.paid(321, 6000, 'under_accepted'),
          '6000 under_accepted pending', 'a first payment awaits its approval');
select is(pg_temp.says(321, 421) || ', ' || pg_temp.collectible(321),
          '1000 / 0, 7000', 'it is no longer due, not yet collected, and nothing is paid back for it');
select is(pg_temp.closed(321),
          'matched', 'and the invoice takes no other payment meanwhile');
select pg_temp.inv(422, -4000, 313, 2);
select is(pg_temp.says(313, 413, 422),
          '0 / 3000 4000', 'a paid invoice has a second credit note');
select is(pg_temp.payout(422),
          '4000 refunded pending, booked nothing', 'whose payout awaits its approval: its entry is written with it');
select is(pg_temp.says(313, 413, 422),
          '0 / 3000 0', 'and is counted as paid back meanwhile');
select pg_temp.inv(324, 10000);
select pg_temp.paid(324, 9000, 'under_accepted');
update public.invoice_matches set status = 'confirmed' where invoice_id = pg_temp.u(324);
select pg_temp.inv(424, -3000, 324, 1);
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'refund', 1);
select set_config('t.asked', pg_temp.run_as(pg_temp.u(1), format('select public.request_refund(%L)::text', pg_temp.u(424))), false);
select is((select e.status || ' ' || (e.payload ->> 'amount_cents') from public.events e
            where e.id = pg_temp.key(current_setting('t.asked'), 'event_id')::uuid),
          'pending 2000', 'whoever approves a payout reads what will be paid back, not the whole credit note');
-- approves the payout the setting p_asked holds, as the owner: what was paid back on credit note p_n, or the refusal
create or replace function pg_temp.approve(p_asked text, p_n int) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin
    update public.events set status = 'confirmed', decided_at = now()
     where id = pg_temp.key(current_setting(p_asked), 'event_id')::uuid;
    select m.paid_cents::text into v from public.invoice_matches m where m.invoice_id = pg_temp.u(p_n);
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'nothing');
end
$f$;
update public.invoice_matches set paid_cents = 10000 where invoice_id = pg_temp.u(324);
select is(pg_temp.says(324, 424),
          '0 / 3000', 'meanwhile the invoice is paid whole, and 30.00 are to be paid back');
select is(pg_temp.approve('t.asked', 424),
          'ERR DK409', 'the approval of 20.00 does not pay out 30.00');
update public.invoice_matches set paid_cents = 8000 where invoice_id = pg_temp.u(324);
select is(pg_temp.approve('t.asked', 424),
          '1000', 'and pays 10.00 when only that is due');
select is(pg_temp.says(324, 424),
          '0 / 0', 'which leaves nothing to pay back');

-- ── nobody asks for these figures from outside ──
select is((select count(*)::int from unnest(array['public.invoice_settled_cents(uuid)', 'public.invoice_still_due_cents(uuid)',
                                             'public.credit_note_refund_due_cents(uuid)']) f
            cross join unnest(array['anon', 'authenticated']) r where has_function_privilege(r, f, 'execute')),
          0, 'the three figures are for the server alone');

select * from finish();
rollback;
