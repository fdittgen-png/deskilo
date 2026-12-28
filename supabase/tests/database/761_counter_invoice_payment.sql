-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4970 (1171): a payment at the till settles an invoice. Two partial payments are two receipts of kind payment, each with
-- its own number, and the invoice is paid once they reach what is due; the same request again is a replay that credits
-- nothing twice. Each refusal before a number is drawn: nothing due, an amount above what is due, an invoice of another
-- business, a cancelled one, another currency, a closed till, tenders that do not add up; France (1187) and Germany (1191)
-- take it as they issue their receipts. The success cases run in Spain, where a receipt is issued without a fiscal chain; Italy states the
-- operation unavailable, as it states its receipts. The payments add nothing to the day's revenue and the drawer counts
-- them. Rolled back.
begin;
select plan(30);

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
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.pay(p_user int, p_ws int, p_req int, p_session uuid, p_invoice uuid, p_amount bigint, p_tenders text default null)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, %s, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_session, p_invoice, p_amount,
    coalesce(p_tenders, format('[{"kind": "cash", "amount_minor": %s}]', p_amount))))
$f$;
create or replace function pg_temp.till(p_req int, p_name text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_name)), 'till_id')
$f$;
create or replace function pg_temp.sopen(p_req int, p_till uuid, p_float bigint) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, %s, null::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_till, p_float)), 'session_id')
$f$;
create or replace function pg_temp.sexp(p_session uuid) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_expected_v1(%L, %L)::text', pg_temp.u(101), p_session)), 'expected_minor')
$f$;
create or replace function pg_temp.due(p_invoice uuid) returns bigint language sql stable as $f$
  select public.invoice_still_due_cents(p_invoice)::bigint
$f$;
create or replace function pg_temp.seq() returns text language sql stable as $f$
  select coalesce((select next_value::text from public.number_sequences where workspace_id = pg_temp.u(101) and journal = 'receipt'), 'none')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cpay-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till ES', 'ES', 'EUR', 'Europe/Madrid', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices"]}'),
  (pg_temp.u(105), 'Other business', 'ES', 'EUR', 'Europe/Madrid', pg_temp.u(4), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(106), 'Till FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(107), 'Till DE', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(108), 'Till FR journalled', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}', '{}'),
  (pg_temp.u(109), 'Till GB', 'GB', 'GBP', 'Europe/London', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(105), pg_temp.u(4), true, true, 'active'),
  (pg_temp.u(206), pg_temp.u(106), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(207), pg_temp.u(107), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(208), pg_temp.u(108), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(209), pg_temp.u(109), pg_temp.u(1), true, true, 'active');
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u(w), 'counter.fiscal_obligation', '"none"'::jsonb from unnest(array[101, 105, 106, 107, 108]) w;
-- invoices of member 203: one of 100.00, one cancelled, one in another currency; one of member 205 in the other business
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, voided_at) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-1', 'Course', '[]', 10000, 'EUR', 'C', 'Till ES', 'O', 'sig', null),
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-2', 'Course', '[]', 5000, 'EUR', 'C', 'Till ES', 'O', 'sig', now()),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-3', 'Course', '[]', 5000, 'USD', 'C', 'Till ES', 'O', 'sig', null),
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-4', 'Course', '[]', 3000, 'EUR', 'C', 'Till ES', 'O', 'sig', null),
  (pg_temp.u(305), pg_temp.u(105), pg_temp.u(205), pg_temp.u(205), 'O-1', 'Other', '[]', 3000, 'EUR', 'O', 'Other', 'O', 'sig', null),
  (pg_temp.u(306), pg_temp.u(106), pg_temp.u(206), pg_temp.u(206), 'FR-1', 'FR', '[]', 3000, 'EUR', 'O', 'FR', 'O', 'sig', null),
  (pg_temp.u(307), pg_temp.u(107), pg_temp.u(207), pg_temp.u(207), 'DE-1', 'DE', '[]', 3000, 'EUR', 'O', 'DE', 'O', 'sig', null),
  (pg_temp.u(308), pg_temp.u(108), pg_temp.u(208), pg_temp.u(208), 'J-1', 'J', '[]', 3000, 'EUR', 'O', 'J', 'O', 'sig', null),
  (pg_temp.u(309), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-5', 'Course', '[]', 2000, 'EUR', 'C', 'Till ES', 'O', 'sig', null),
  (pg_temp.u(310), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-6', 'Course', '[]', 2000, 'EUR', 'C', 'Till ES', 'O', 'sig', null),
  (pg_temp.u(311), pg_temp.u(109), pg_temp.u(209), pg_temp.u(209), 'GB-1', 'GB', '[]', 3000, 'GBP', 'O', 'GB', 'O', 'sig', null);
-- a validation policy for invoice payments: a till payment is confirmed at once all the same
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
select set_config('t.till', pg_temp.till(9001, 'Till 1'), false);
select set_config('t.s', pg_temp.sopen(9002, current_setting('t.till')::uuid, 10000), false);

-- ── two partial payments, each its own receipt, and the invoice paid ──
select set_config('t.p1', pg_temp.pay(1, 101, 9101, current_setting('t.s')::uuid, pg_temp.u(301), 4000), false);
select is(pg_temp.f(current_setting('t.p1'), 'due_after_minor'), '6000', 'a payment of 40.00 on an invoice of 100.00 leaves 60.00 due');
select is((select kind || '/' || source_kind || '/' || source_ref || '/' || total_minor from public.counter_receipts
            where id = pg_temp.f(current_setting('t.p1'), 'receipt_id')::uuid),
          'payment/invoice/' || pg_temp.u(301) || '/4000', 'it is a receipt of kind payment whose source is the invoice');
select is((select status from public.invoice_matches where invoice_id = pg_temp.u(301)), 'confirmed', 'confirmed at once, a validation policy notwithstanding');
select is((select count(*)::int from public.event_decisions d join public.invoice_match_payments jr on jr.event_id = d.event_id
            where jr.invoice_id = pg_temp.u(301) and d.member_id = pg_temp.u(201) and d.decision = 'accept'), 1,
          'recorded as the cashier''s decision');
select is(pg_temp.f(pg_temp.pay(1, 101, 9101, current_setting('t.s')::uuid, pg_temp.u(301), 4000), 'replayed'), 'true', 'the same request again is a replay');
select is((select count(*)::int from public.ledger_entries where member_id = pg_temp.u(203) and kind = 'credit'), 1, 'and credits nothing twice');
select set_config('t.p2', pg_temp.pay(1, 101, 9102, current_setting('t.s')::uuid, pg_temp.u(301), 6000), false);
select is(pg_temp.f(current_setting('t.p2'), 'due_after_minor'), '0', 'a second payment of 60.00 pays the rest');
select isnt(pg_temp.f(current_setting('t.p2'), 'number'), pg_temp.f(current_setting('t.p1'), 'number'), 'under a receipt number of its own');
select is((select paid_cents || '/' || resolution from public.invoice_matches where invoice_id = pg_temp.u(301)), '10000/exact', 'the invoice is paid');
select set_config('t.p4', pg_temp.pay(1, 101, 9103, current_setting('t.s')::uuid, pg_temp.u(309), 500, '[{"kind": "other", "amount_minor": 500}]'), false);
select is((select e.status from public.events e join public.invoice_match_payments jr on jr.event_id = e.id
            join public.counter_receipts r on (r.frozen #>> '{settles,ledger_id}')::uuid = jr.payment_ledger_id
           where r.id = pg_temp.f(current_setting('t.p4'), 'receipt_id')::uuid), 'pending',
          'a payment in another tender waits for the business''s validation');
select set_config('t.p5', pg_temp.pay(3, 101, 9104, current_setting('t.s')::uuid, pg_temp.u(310), 500), false);
select is((select status from public.invoice_matches where invoice_id = pg_temp.u(310)), 'pending',
          'a cashier paying their own invoice waits for the business''s validation, even in cash');

-- ── refusals, before a number is drawn ──
select set_config('t.seq', pg_temp.seq(), false);
select is(pg_temp.pay(1, 101, 9201, current_setting('t.s')::uuid, pg_temp.u(301), 100), 'ERR DKL18', 'nothing due: refused');
select is(pg_temp.pay(1, 101, 9202, current_setting('t.s')::uuid, pg_temp.u(304), 3001), 'ERR DKL19 {"due_minor": 3000}', 'an amount above what is due: refused');
select is(pg_temp.pay(1, 101, 9203, current_setting('t.s')::uuid, pg_temp.u(305), 1000), 'ERR DKL20', 'an invoice of another business: refused');
select is(pg_temp.pay(1, 101, 9204, current_setting('t.s')::uuid, pg_temp.u(302), 1000), 'ERR DKL21 voided', 'a cancelled invoice: refused');
select is(pg_temp.pay(1, 101, 9205, current_setting('t.s')::uuid, pg_temp.u(303), 1000), 'ERR DKL22', 'an invoice in another currency: refused');
select is(pg_temp.pay(1, 101, 9206, current_setting('t.s')::uuid, pg_temp.u(304), 1000, '[{"kind": "cash", "amount_minor": 900}]'),
          'ERR DKL06 tender_sum', 'tenders that do not add up to the amount: refused');
select is(left(pg_temp.pay(1, 101, 9207, null, pg_temp.u(304), 1000), 9), 'ERR DKL12', 'without an open till: refused');
select is(left(pg_temp.pay(1, 106, 9208, null, pg_temp.u(306), 1000), 1), '{', 'France takes it as it issues its receipts: here without a fiscal register');
select is(left(pg_temp.pay(1, 107, 9209, null, pg_temp.u(307), 1000), 1), '{', 'Germany takes it as it issues its receipts: here without a register obligation (signed under one)');
select is((select outcome from public.counter_country_operations where country_code = 'IT' and operation = 'settle_invoice' and regime = 'none'),
          'unavailable', 'Italy states it unavailable, as it states its receipts');
select is(left(pg_temp.pay(1, 109, 9211, null, pg_temp.u(311), 1000), 9), 'ERR DKL01', 'a British business that has declared nothing is refused, as everywhere');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(109), 'counter.fiscal_obligation', '"none"'::jsonb);
select is(pg_temp.f(pg_temp.pay(1, 109, 9212, null, pg_temp.u(311), 1000), 'due_after_minor'), '2000', 'the United Kingdom takes it once the business declares that it needs no fiscal register');
-- a journalled till journals a payment outside the sales totals (1187, pgTAP 786); like every till with sessions, it takes
-- one only in an open session
select is(left(pg_temp.pay(1, 108, 9210, null, pg_temp.u(308), 1000), 9), 'ERR DKL12',
          'a journalled till takes it in an open session only, as every till with sessions');
select is(pg_temp.seq(), current_setting('t.seq'), 'and no receipt number was drawn');

-- ── revenue and the drawer ──
select is(pg_temp.sexp(current_setting('t.s')::uuid), '20500', 'the drawer counts the payments: 100.00 float + 105.00 paid in cash');
-- the fixture's own setting is journalled as a parameter change (counter_journal_on_setting): only receipts count here
select is((select count(*)::int from public.counter_journal_entries
            where workspace_id = pg_temp.u(108) and kind in ('receipt', 'correction')), 0,
          'the journal holds nothing of the refused payment');
select is((select count(*)::int from public.counter_receipts where workspace_id = pg_temp.u(108)), 0,
          'and no receipt was written for it');

-- ── no revenue: the session closes on the counted cash, and the day close counts no sale ──
select is(pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_close_v1(%L, %L, %L, %s, null::jsonb, null, 0)::text',
  pg_temp.u(101), pg_temp.u(9401), current_setting('t.s'), 20500)), 'difference_minor'), '0', 'the session closes on the cash counted, with no difference');
select is(pg_temp.run_as(pg_temp.u(1), format('select public.counter_day_close_v1(%L, %L, null, %L)::text',
  pg_temp.u(101), pg_temp.u(9402), public.workspace_today(pg_temp.u(101))))::jsonb #>> '{report,sales_total_minor}', '0',
  'and the day close counts no revenue from the payments');

select * from finish();
rollback;
