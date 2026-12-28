-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5031 (1174): a payment of an invoice taken at the till is reversed at the till. The reversal is a receipt of kind
-- payment that corrects the payment, with the same tenders paid back out of the drawer; it posts a refund charge of the
-- same amount, linked to the payment's credit, records an invoice_payment_reversed event, and the invoice's part paid by
-- it goes, so what is due reopens. The credit stays (the ledger is append-only) and counts as used whole: it is no
-- credit on the customer's statement, and monthly invoicing bills neither entry. The latest payment of an invoice is
-- reversed first; the same request again is a replay. Refused: without recordOutgoingPayments, without an open till,
-- a receipt that is no payment, a payment already reversed, one awaiting its validation. A journalled till asks for the same
-- things (its reversal is proved in 786, a German one in 782). Rolled back.
begin;
select plan(23);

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
create or replace function pg_temp.pay(p_req int, p_session uuid, p_invoice uuid, p_amount bigint, p_kind text default 'cash')
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, %s, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_session, p_invoice, p_amount,
    format('[{"kind": "%s", "amount_minor": %s}]', p_kind, p_amount)))
$f$;
create or replace function pg_temp.rev(p_user int, p_ws int, p_req int, p_session uuid, p_receipt uuid)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_invoice_payment_reverse_v1(%L, %L, %L, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_session, p_receipt))
$f$;
create or replace function pg_temp.receipt(p text) returns uuid language sql immutable as $f$
  select (p::jsonb ->> 'receipt_id')::uuid
$f$;
create or replace function pg_temp.credit(p_receipt uuid) returns uuid language sql stable as $f$
  select (frozen #>> '{settles,ledger_id}')::uuid from public.counter_receipts where id = p_receipt
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'crev-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Till ES', 'ES', 'EUR', 'Europe/Madrid', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices"]}'),
  (pg_temp.u(108), 'Till FR journalled', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(208), pg_temp.u(108), pg_temp.u(1), true, true, 'active');
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u(w), 'counter.fiscal_obligation', '"none"'::jsonb from unnest(array[101, 108]) w;
-- invoices of member 203: one of 100.00 paid in two parts, one of 30.00 paid in another tender (awaiting validation)
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-1', 'Course', '[]', 10000, 'EUR', 'C', 'Till ES', 'O', 'sig'),
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'F-4', 'Course', '[]', 3000, 'EUR', 'C', 'Till ES', 'O', 'sig');
-- a validation policy for invoice payments: cash at the till is confirmed at once, another tender waits
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'invoice_payment', 1);
select set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
  pg_temp.u(101), pg_temp.u(9001), 'Till 1')), 'till_id'), false);
select set_config('t.s', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, %s, null::jsonb)::text',
  pg_temp.u(101), pg_temp.u(9002), current_setting('t.till'), 10000)), 'session_id'), false);
-- the two payments are booked one after the other (matched_at orders them)
select set_config('t.p1', pg_temp.pay(9101, current_setting('t.s')::uuid, pg_temp.u(301), 4000), false);
update public.invoice_match_payments set matched_at = matched_at - interval '1 minute'
 where payment_ledger_id = pg_temp.credit(pg_temp.receipt(current_setting('t.p1')));
select set_config('t.p2', pg_temp.pay(9102, current_setting('t.s')::uuid, pg_temp.u(301), 6000), false);
select set_config('t.p4', pg_temp.pay(9103, current_setting('t.s')::uuid, pg_temp.u(304), 500, 'other'), false);
select is((select paid_cents || '/' || resolution from public.invoice_matches where invoice_id = pg_temp.u(301)), '10000/exact',
          'the fixture: the invoice is paid by two payments at the till');

-- ── refusals ──
select is(pg_temp.rev(1, 101, 9201, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p1'))), 'ERR DKL23 later_payments',
          'the first payment of an invoice is reversed after the later ones');
select is(pg_temp.rev(2, 101, 9202, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p2'))), 'ERR DKN01',
          'without recordOutgoingPayments: refused');
select is(left(pg_temp.rev(1, 101, 9203, null, pg_temp.receipt(current_setting('t.p2'))), 9), 'ERR DKL12', 'without an open till: refused');
select is(pg_temp.rev(1, 101, 9204, current_setting('t.s')::uuid, pg_temp.u(999)), 'ERR DKL23 not_payment', 'a receipt that is no payment: refused');
select is(pg_temp.rev(1, 101, 9205, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p4'))), 'ERR DKL23 pending',
          'a payment awaiting its validation: refused (it is rejected there)');
select is(left(pg_temp.rev(1, 108, 9206, null, pg_temp.u(999)), 9), 'ERR DKL12', 'a journalled till asks for the open till, as every other');

-- ── the later payment reversed ──
select set_config('t.r2', pg_temp.rev(1, 101, 9301, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p2'))), false);
select is(pg_temp.f(current_setting('t.r2'), 'due_after_minor'), '6000', 'reversing the payment of 60.00 reopens 60.00 due');
select is((select kind || '/' || total_minor || '/' || (corrects_receipt_id = pg_temp.receipt(current_setting('t.p2')))::text
             from public.counter_receipts where id = pg_temp.receipt(current_setting('t.r2'))),
          'payment/6000/true', 'a receipt of kind payment corrects the payment');
select is((select string_agg(kind || ':' || amount_minor, ',') from public.counter_tenders where receipt_id = pg_temp.receipt(current_setting('t.r2'))),
          'cash:6000', 'with the same tenders paid back');
select is((select le.kind || '/' || le.category || '/' || le.amount_cents from public.counter_payment_reversals r
             join public.ledger_entries le on le.id = r.ledger_reversal_id
            where r.payment_ledger_id = pg_temp.credit(pg_temp.receipt(current_setting('t.p2')))),
          'charge/refund/6000', 'a refund charge of the same amount offsets the credit, linked to it');
select is((select count(*)::int from public.ledger_entries where member_id = pg_temp.u(203) and kind = 'credit'), 3,
          'the credit stays: nothing is deleted from the ledger');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'invoice_payment_reversed'
             and payload ->> 'invoice_id' = pg_temp.u(301)::text), 1, 'an invoice_payment_reversed event records it');
select is((select paid_cents || '/' || resolution from public.invoice_matches where invoice_id = pg_temp.u(301)), '4000/under_accepted',
          'the invoice keeps the first payment as a part payment');
select is(public.payment_used_cents(pg_temp.credit(pg_temp.receipt(current_setting('t.p2')))), 6000::bigint,
          'the reversed credit counts as used whole: it pays nothing again');
select is((select count(*)::int from public.customer_statement_items(pg_temp.u(101), pg_temp.u(203), now() + interval '1 second')
            where item_id = pg_temp.credit(pg_temp.receipt(current_setting('t.p2')))), 0,
          'and is no credit on the customer''s statement');
-- the month's lines are read as the owner (member_statement checks who may see a member's finances)
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
select ok(not jsonb_path_exists(public.invoice_lines_for(pg_temp.u(203), to_char(public.workspace_today(pg_temp.u(101)), 'YYYY-MM'), 'full'),
            '$[*] ? (@.kind == "refund" || @.kind == "payment")'),
          'monthly invoicing bills neither the credit nor its reversal');
select set_config('request.jwt.claims', '', true);
select is(pg_temp.f(pg_temp.rev(1, 101, 9301, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p2'))), 'replayed'), 'true',
          'the same request again is a replay');
select is(pg_temp.rev(1, 101, 9302, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p2'))), 'ERR DKL23 reversed',
          'a payment already reversed: refused');

-- ── then the first one ──
select is(pg_temp.f(pg_temp.rev(1, 101, 9303, current_setting('t.s')::uuid, pg_temp.receipt(current_setting('t.p1'))), 'due_after_minor'), '10000',
          'reversing the first payment reopens the whole invoice');
select is((select count(*)::int from public.invoice_matches where invoice_id = pg_temp.u(301)), 0, 'and its match goes');
select is(pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_expected_v1(%L, %L)::text', pg_temp.u(101), current_setting('t.s'))),
            'expected_minor'), '10000', 'the drawer paid both back: the float is left');
select is((select count(*)::int from public.counter_payment_reversals where workspace_id = pg_temp.u(101)), 2, 'two reversals recorded');

select * from finish();
rollback;
