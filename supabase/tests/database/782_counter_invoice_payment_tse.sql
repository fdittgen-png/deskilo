-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5016 (1191): in Germany, under the register obligation, a till payment of an invoice is signed by the TSE first: a
-- receipt that settles a receivable (Forderungsauflösung), the amount per payment type and the whole amount under the
-- VAT rate NULL, no VAT split. Unsigned it is refused before any number; asked by the cashier (transfer kind
-- invoice_payment), signed or failed in an outage, it is written once and its receipt carries the TSE block. The
-- reversal is signed the same way (1485): the amounts go out, so they are signed below zero and stored above it; made in a
-- later shift, that shift's drawer pays it. Germany's settle_invoice rows are open. Rolled back.
begin;
select plan(27);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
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
create or replace function pg_temp.pay(p_req int, p_invoice int, p_amount bigint, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, %s, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), current_setting('t.s'), pg_temp.u(p_invoice), p_amount, p_tenders))
$f$;
create or replace function pg_temp.ask(p_req int, p_invoice int, p_amount bigint, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_transfer_begin_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('kind', 'invoice_payment', 'session_id', current_setting('t.s'),
      'invoice_id', pg_temp.u(p_invoice), 'amount_minor', p_amount, 'tenders', p_tenders::jsonb)))
$f$;
create or replace function pg_temp.rev(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_reverse_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), current_setting('t.s'), p_receipt))
$f$;
create or replace function pg_temp.ask_rev(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_transfer_begin_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('kind', 'invoice_payment_reversal', 'session_id', current_setting('t.s'), 'receipt_id', p_receipt)))
$f$;
-- the TSE's answer to a transaction it signed
create or replace function pg_temp.signed(p_number int) returns jsonb language sql as $f$
  select jsonb_build_object('number', p_number, 'time_start', 1764770000, 'time_end', 1764770002, 'signature', jsonb_build_object('value', 'c2lnbmF0dXJl',
    'algorithm', 'ecdsa-plain-SHA256', 'counter', 500 + p_number, 'public_key', 'cHVibGlj'), 'tss_serial_number', 'tss-serial-1',
    'client_serial_number', 'client-serial-1', 'qr_code_data', 'V0;' || p_number)
$f$;
-- what a refused command says is to be signed: per payment type, and per VAT rate
create or replace function pg_temp.to_sign(p text) returns text language sql immutable as $f$
  select left(p, 9) || ' ' || (substr(p, 10)::jsonb ->> 'reason') || ' ' || (substr(p, 10)::jsonb #>> '{signed_data,receipt_type}') || ' '
    || (select string_agg((e ->> 'payment_type') || ':' || (e ->> 'amount'), ',' order by e ->> 'payment_type')
          from jsonb_array_elements(substr(p, 10)::jsonb #> '{signed_data,amounts_per_payment_type}') e) || ' '
    || (select string_agg((e ->> 'vat_rate') || ':' || (e ->> 'amount'), ',') from jsonb_array_elements(substr(p, 10)::jsonb #> '{signed_data,amounts_per_vat_rate}') e)
$f$;
-- what the TSE answered, recorded as the edge function records it (the service role)
create or replace function pg_temp.record(p_tx text, p_state text, p_answer jsonb) returns text language plpgsql as $f$
declare v text;
begin
  begin
    v := public.counter_tse_record_v1(pg_temp.u(101), p_tx::uuid, p_state, p_answer)::text;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  return v;
end
$f$;
create or replace function pg_temp.seq() returns text language sql stable as $f$
  select coalesce((select next_value::text from public.number_sequences where workspace_id = pg_temp.u(101) and journal = 'receipt'), 'none')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cpaytse-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Bäckerei Forderung', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"register_required"'::jsonb);
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, voided_at) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'R-1', 'Torte', '[]', 5000, 'EUR', 'C', 'B', 'O', 'sig', null),
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'R-2', 'Torte', '[]', 2000, 'EUR', 'C', 'B', 'O', 'sig', null),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'R-3', 'Torte', '[]', 10000, 'EUR', 'C', 'B', 'O', 'sig', null);
do $d$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(7001), 'Kasse 1')), 'till_id'), false);
  perform set_config('t.s', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7002), current_setting('t.till'))), 'session_id'), false);
  perform pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(901), '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'));
end $d$;

-- ── the registry ──
select is((select string_agg(regime || ':' || outcome || ':' || adapter, ',' order by regime) from public.counter_country_operations
            where country_code = 'DE' and operation = 'settle_invoice'),
  'none:supported:counter_receipt_v1,register_required:supported:fiskaly_sign_de_v2',
  'Germany states settle_invoice as it states issue_receipt: the TSE adapter under the register obligation');

-- ── unsigned: refused before any number, with what to sign ──
select set_config('t.u1', pg_temp.pay(9101, 301, 3000, '[{"kind": "cash", "amount_minor": 1000}, {"kind": "other", "amount_minor": 2000}]'), false);
select is(left(current_setting('t.u1'), 9) || ' ' || (substr(current_setting('t.u1'), 10)::jsonb ->> 'reason'), 'ERR DKL01 tse_unsigned',
  'an unsigned payment of an invoice is refused: the TSE signs it first');
select is(pg_temp.seq(), 'none', 'nothing is numbered before the TSE signed it');
select is((substr(current_setting('t.u1'), 10)::jsonb #>> '{signed_data,receipt_type}') || ' '
          || (substr(current_setting('t.u1'), 10)::jsonb #>> '{signed_data,amounts_per_vat_rate}'),
  'RECEIPT [{"amount": "30.00", "vat_rate": "NULL"}]',
  'it is signed as a receipt settling a receivable: the whole amount under the VAT rate NULL, no VAT split');
select is((substr(current_setting('t.u1'), 10)::jsonb #>> '{signed_data,amounts_per_payment_type}'),
  '[{"amount": "10.00", "payment_type": "CASH", "currency_code": "EUR"}, {"amount": "20.00", "payment_type": "NON_CASH", "currency_code": "EUR"}]',
  'with the amount per payment type: cash and the rest');

-- ── the cashier asks the TSE; signed, the payment is written once with the TSE block ──
select set_config('t.a1', pg_temp.ask(9101, 301, 3000, '[{"kind": "cash", "amount_minor": 1000}, {"kind": "other", "amount_minor": 2000}]'), false);
select is(pg_temp.f(current_setting('t.a1'), 'kind') || ' ' || pg_temp.f(current_setting('t.a1'), 'state') || ' '
          || (current_setting('t.a1')::jsonb #>> '{schema,standard_v1,receipt,receipt_type}'),
  'invoice_payment requested RECEIPT', 'the cashier asks for the payment''s own transaction, a receipt to sign');
select is(pg_temp.seq(), 'none', 'asking runs the payment only to read what it signs: nothing is numbered');
select is(pg_temp.f(pg_temp.ask(9101, 301, 3000, '[{"kind": "cash", "amount_minor": 1000}, {"kind": "other", "amount_minor": 2000}]'), 'tx_id'),
  pg_temp.f(current_setting('t.a1'), 'tx_id'), 'asked again, the same transaction');
do $d$ begin
  perform pg_temp.record(pg_temp.f(current_setting('t.a1'), 'tx_id'), 'signed', jsonb_build_object('number', 77, 'time_start', 1764770000,
    'time_end', 1764770002, 'signature', jsonb_build_object('value', 'c2lnbmF0dXJl', 'algorithm', 'ecdsa-plain-SHA256', 'counter', 501,
    'public_key', 'cHVibGlj'), 'tss_serial_number', 'tss-serial-1', 'client_serial_number', 'client-serial-1',
    'qr_code_data', 'V0;client-serial-1;Kassenbeleg-V1;Beleg^0.00_0.00_0.00_0.00_30.00^10.00:Bar_20.00:Unbar'));
end $d$;
select set_config('t.p1', pg_temp.pay(9101, 301, 3000, '[{"kind": "cash", "amount_minor": 1000}, {"kind": "other", "amount_minor": 2000}]'), false);
select is(pg_temp.f(current_setting('t.p1'), 'due_after_minor'), '2000', 'signed, the payment is written: 20.00 stays due');
select is((select (frozen #>> '{tse,state}') || ' ' || (frozen #>> '{tse,number}') || ' ' || (frozen #>> '{tse,qr_code_data}') || ' ' || kind || ' ' || tax_minor
             from public.counter_receipts where id = pg_temp.f(current_setting('t.p1'), 'receipt_id')::uuid),
  'signed 77 V0;client-serial-1;Kassenbeleg-V1;Beleg^0.00_0.00_0.00_0.00_30.00^10.00:Bar_20.00:Unbar payment 0',
  'its receipt carries what the TSE signed and its QR code, and no tax');
select is(pg_temp.f(pg_temp.pay(9101, 301, 3000, '[{"kind": "cash", "amount_minor": 1000}, {"kind": "other", "amount_minor": 2000}]'), 'receipt_id'),
  pg_temp.f(current_setting('t.p1'), 'receipt_id'), 'the same request again is the same receipt, never a second one');

-- ── what was signed is what is written: another amount under the same transaction is refused ──
select is(left(pg_temp.pay(9102, 302, 1500, '[{"kind": "cash", "amount_minor": 1500}]'), 9), 'ERR DKL01',
  'a payment with no transaction of its own is refused');
do $d$ begin
  perform set_config('t.a2', pg_temp.ask(9102, 302, 1500, '[{"kind": "cash", "amount_minor": 1500}]'), false);
  perform pg_temp.record(pg_temp.f(current_setting('t.a2'), 'tx_id'), 'failed', '{"reason": "unreachable"}');
end $d$;
select is(left(pg_temp.pay(9102, 302, 1400, '[{"kind": "cash", "amount_minor": 1400}]'), 9), 'ERR DKL01',
  'another amount than the one signed is refused');

-- ── the outage: failed, the payment is written and its receipt says so ──
select set_config('t.p2', pg_temp.pay(9102, 302, 1500, '[{"kind": "cash", "amount_minor": 1500}]'), false);
select is((select (frozen #>> '{tse,state}') || ' ' || (frozen #>> '{tse,failure}') || ' ' || coalesce(frozen #>> '{tse,number}', 'no number')
             from public.counter_receipts where id = pg_temp.f(current_setting('t.p2'), 'receipt_id')::uuid),
  'failed unreachable no number', 'in an outage the payment is written, its receipt marked as the TSE''s failure');

-- ── the reversal, in a later shift: signed first, below zero, and paid out of that shift's drawer ──
do $d$ begin
  perform pg_temp.record(pg_temp.f(pg_temp.ask(9103, 303, 10000, '[{"kind": "cash", "amount_minor": 10000}]'), 'tx_id'), 'signed', pg_temp.signed(78));
  perform set_config('t.p3', pg_temp.pay(9103, 303, 10000, '[{"kind": "cash", "amount_minor": 10000}]'), false);
  perform set_config('t.s1', current_setting('t.s'), false);
  perform set_config('t.closed', pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text',
    pg_temp.u(101), pg_temp.u(7003), current_setting('t.s'), 22500, null, null, 0)), false);
  perform set_config('t.s', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7004), current_setting('t.till'))), 'session_id'), false);
  perform set_config('t.n', pg_temp.seq(), false);
end $d$;
select is(pg_temp.f(current_setting('t.closed'), 'difference_minor'), '0', 'the first shift closes with the payments in its drawer');
select is(pg_temp.to_sign(pg_temp.rev(9201, pg_temp.f(current_setting('t.p3'), 'receipt_id'))),
  'ERR DKL01 tse_unsigned RECEIPT CASH:-100.00 NULL:-100.00', 'an unsigned reversal is refused, with the amount going out to sign');
select is(pg_temp.seq(), current_setting('t.n'), 'before a number is taken');
select set_config('t.a3', pg_temp.ask_rev(9201, pg_temp.f(current_setting('t.p3'), 'receipt_id')), false);
select is(pg_temp.f(current_setting('t.a3'), 'kind') || ' ' || pg_temp.f(current_setting('t.a3'), 'state') || ' ' || pg_temp.seq(),
  'invoice_payment_reversal requested ' || current_setting('t.n'), 'the cashier asks for the reversal''s own transaction, which numbers nothing');
do $d$ begin perform pg_temp.record(pg_temp.f(current_setting('t.a3'), 'tx_id'), 'signed', pg_temp.signed(79)); end $d$;
select is(pg_temp.to_sign(pg_temp.rev(9201, pg_temp.f(current_setting('t.p2'), 'receipt_id'))),
  'ERR DKL01 tse_unsigned RECEIPT CASH:-15.00 NULL:-15.00', 'a reversal of another amount than the one signed is refused');
select set_config('t.v3', pg_temp.rev(9201, pg_temp.f(current_setting('t.p3'), 'receipt_id')), false);
select is(pg_temp.f(current_setting('t.v3'), 'due_after_minor'), '10000', 'signed, the reversal is written: the whole invoice is due again');
select is((select kind || ' ' || total_minor || ' ' || (corrects_receipt_id = pg_temp.f(current_setting('t.p3'), 'receipt_id')::uuid)::text || ' '
                  || (frozen #>> '{tse,state}') || ' ' || (frozen #>> '{tse,number}')
             from public.counter_receipts where id = pg_temp.f(current_setting('t.v3'), 'receipt_id')::uuid),
  'payment 10000 true signed 79', 'stored above zero, naming the payment, with what the TSE signed');
select is(pg_temp.f(pg_temp.rev(9201, pg_temp.f(current_setting('t.p3'), 'receipt_id')), 'receipt_id'), pg_temp.f(current_setting('t.v3'), 'receipt_id'),
  'the same request again is the same receipt');
select is(public.counter_session_invoice_cash(current_setting('t.s1')::uuid) || ' ' || public.counter_session_invoice_cash(current_setting('t.s')::uuid),
  '12500 -10000', 'the first shift keeps its cash, the second pays 100.00 out, once');

-- ── a reversal in an outage, and one of two payment types ──
do $d$ begin
  perform pg_temp.record(pg_temp.f(pg_temp.ask_rev(9202, pg_temp.f(current_setting('t.p2'), 'receipt_id')), 'tx_id'), 'failed', '{"reason": "unreachable"}');
  perform set_config('t.v2', pg_temp.rev(9202, pg_temp.f(current_setting('t.p2'), 'receipt_id')), false);
end $d$;
select is((select (frozen #>> '{tse,state}') || ' ' || coalesce(frozen #>> '{tse,number}', 'no number')
             from public.counter_receipts where id = pg_temp.f(current_setting('t.v2'), 'receipt_id')::uuid),
  'failed no number', 'in an outage the reversal is written, its receipt says so');
select is(pg_temp.to_sign(pg_temp.rev(9203, pg_temp.f(current_setting('t.p1'), 'receipt_id'))),
  'ERR DKL01 tse_unsigned RECEIPT CASH:-10.00,NON_CASH:-20.00 NULL:-30.00', 'a payment of two types goes out by type');
do $d$ begin
  perform pg_temp.record(pg_temp.f(pg_temp.ask_rev(9203, pg_temp.f(current_setting('t.p1'), 'receipt_id')), 'tx_id'), 'signed', pg_temp.signed(80));
  perform set_config('t.v1', pg_temp.rev(9203, pg_temp.f(current_setting('t.p1'), 'receipt_id')), false);
end $d$;
select is((select string_agg(kind || ':' || amount_minor, ',' order by part) from public.counter_tenders where receipt_id = pg_temp.f(current_setting('t.v1'), 'receipt_id')::uuid)
          || ' ' || public.counter_session_invoice_cash(current_setting('t.s1')::uuid) || ' ' || public.counter_session_invoice_cash(current_setting('t.s')::uuid),
  'cash:1000,other:2000 12500 -12500', 'signed, it goes out in both types; all payments given back, the two shifts add up to zero');

-- ── the transfer kind is known ──
select is((select string_agg(transfer_kind || ':' || state, ',' order by transfer_kind, state) from public.counter_tse_transactions
            where workspace_id = pg_temp.u(101)),
  'invoice_payment:failed,invoice_payment:signed,invoice_payment:signed,invoice_payment_reversal:failed,invoice_payment_reversal:signed,invoice_payment_reversal:signed',
  'each payment and each reversal is its own transaction of its kind');

select * from finish();
rollback;
