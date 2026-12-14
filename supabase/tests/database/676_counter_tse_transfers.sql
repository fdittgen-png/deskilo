-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4614: in Germany, under a cash-register obligation, money moved at the till without a sale is signed by the TSE first:
-- cash paid in or out of a drawer and the refund of a correction. Each is its own transaction, receipt type TRANSFER, the
-- amount per payment type (CASH, NON_CASH; positive in, negative out) and the same amount under the VAT rate NULL, asked
-- by the cashier once per request; the command is refused without a signed or failed transaction, or when what was
-- signed is not what it records. Rolled back.
begin;
select plan(14);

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
-- a draft of one of an item (p_item: 301 Brot at 2.38, 302 Brötchen at 1.19, 303 Brezel at 0.95)
create or replace function pg_temp.draft(p_req int, p_item int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_object('source_ref', 'tse-' || p_req, 'till_id', current_setting('t.till'),
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', '1')))::text))
$f$;
create or replace function pg_temp.fin(p_req int, p_receipt text, p_cents bigint, p_kind text default 'cash') returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_finalize_v1(%L, %L, %L, 1, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_receipt, format('[{"kind": "%s", "amount_minor": %s}]', p_kind, p_cents)))
$f$;
create or replace function pg_temp.begin_tx(p_receipt text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_begin_v1(%L, %L, 1, %L::jsonb)::text', pg_temp.u(101),
    p_receipt, format('[{"kind": "cash", "amount_minor": %s}]', p_cents)))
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
create or replace function pg_temp.signed(n int) returns jsonb language sql immutable as $f$
  select jsonb_build_object('number', n, 'time_start', 1764770000 + n, 'time_end', 1764770002 + n,
    'signature', jsonb_build_object('value', 'c2lnbmF0dXJl' || n, 'algorithm', 'ecdsa-plain-SHA256', 'counter', 100 + n, 'public_key', 'cHVibGlj'),
    'tss_serial_number', 'tss-serial-1', 'client_serial_number', 'client-serial-1', 'qr_code_data', 'V0;till-1;Kassenbeleg-V1;' || n)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ctse-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Bäckerei DE', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
-- #4932 (1183): this business's tills are commissioned outside this test: an owner's exemption stands for the evidence
insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id)
select w.id, w.country_code, 'fixture: the commissioning is proved in 777', now() + make_interval(days => 1), pg_temp.u(201)
  from public.workspaces w where w.id = pg_temp.u(101);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Regelsatz', 19, 'S', true, 'standard');
insert into public.services (id, workspace_id, name, price_cents, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Brot', 238, true),
  (pg_temp.u(302), pg_temp.u(101), 'Brötchen', 119, true),
  (pg_temp.u(303), pg_temp.u(101), 'Brezel', 95, true);
do $d$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(7001), 'Kasse 1')), 'till_id'), false);
  perform pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7002), current_setting('t.till')));
end $d$;


create function pg_temp.entry(p_req int, p_kind text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_cash_entry_v1(%L, %L, %L, %L, %s, ''change'', null)::text',
    pg_temp.u(101), pg_temp.u(p_req), current_setting('t.session'), p_kind, p_cents))
$f$;
create function pg_temp.begin_entry(p_req int, p_kind text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_transfer_begin_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('kind', p_kind, 'session_id', current_setting('t.session'),
      'amount_minor', p_cents, 'reason', 'change')))
$f$;
create function pg_temp.refunds(p_cents bigint) returns jsonb language sql as $f$
  select jsonb_build_array(jsonb_build_object('kind', 'cash', 'amount_minor', p_cents, 'till_id', current_setting('t.till')))
$f$;
create function pg_temp.refund(p_req int, p_correction text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_refund_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_correction, pg_temp.refunds(p_cents)))
$f$;
create function pg_temp.begin_refund(p_req int, p_correction text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_transfer_begin_v1(%L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('kind', 'refund', 'correction_id', p_correction, 'refunds', pg_temp.refunds(p_cents))))
$f$;
create function pg_temp.pay(p_begun text) returns text language sql as $f$
  select (p_begun::jsonb #>> '{schema,standard_v1,receipt,receipt_type}') || ' '
      || (p_begun::jsonb #>> '{schema,standard_v1,receipt,amounts_per_payment_type,0,payment_type}') || ' '
      || (p_begun::jsonb #>> '{schema,standard_v1,receipt,amounts_per_payment_type,0,amount}') || ' '
      || (p_begun::jsonb #>> '{schema,standard_v1,receipt,amounts_per_vat_rate,0,vat_rate}') || ' '
      || (p_begun::jsonb #>> '{schema,standard_v1,receipt,amounts_per_vat_rate,0,amount}')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(901), '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'));
select set_config('t.session', (select s.id::text from public.counter_till_sessions s where s.workspace_id = pg_temp.u(101) and s.state = 'open'), false);

-- cash paid in: refused unsigned, nothing recorded
select is(left(pg_temp.entry(3100, 'paid_in', 5000), 9), 'ERR DKL01', 'cash paid in at a German till is not recorded unsigned');
select is((select count(*)::int from public.counter_cash_entries where request_id = pg_temp.u(3100)), 0, 'and nothing is recorded');

-- its transaction: TRANSFER, CASH in, the same amount not taxable; once per request
select set_config('t.e1', pg_temp.begin_entry(3100, 'paid_in', 5000), false);
select is(pg_temp.pay(current_setting('t.e1')), 'TRANSFER CASH 50.00 NULL 50.00', 'paid in is signed as a transfer of cash in, not taxable');
select is(pg_temp.f(pg_temp.begin_entry(3100, 'paid_in', 5000), 'tx_id'), pg_temp.f(current_setting('t.e1'), 'tx_id'),
  'asked again for the same request, the same transaction');
select is((select count(*)::int from public.counter_tse_transactions where transfer_request_id = pg_temp.u(3100)), 1, 'never a second one');
select is((select transfer_kind || ' ' || (till_id::text = current_setting('t.till'))::text from public.counter_tse_transactions
            where transfer_request_id = pg_temp.u(3100)), 'paid_in true', 'at the till of the session');

-- signed, the entry is recorded
select pg_temp.record(pg_temp.f(current_setting('t.e1'), 'tx_id'), 'signed', pg_temp.signed(1));
select ok(pg_temp.entry(3100, 'paid_in', 5000) like '{%', 'signed, cash paid in is recorded');

-- cash paid out: the amount out, negative
select set_config('t.e2', pg_temp.begin_entry(3200, 'paid_out', 2000), false);
select is(pg_temp.pay(current_setting('t.e2')), 'TRANSFER CASH -20.00 NULL -20.00', 'paid out is signed as cash out');

-- what is signed must be what is recorded
do $d$ begin
  update public.counter_tse_transactions set signed_data = jsonb_set(signed_data, '{amounts_per_payment_type,0,amount}', '"-10.00"')
   where tx_id = pg_temp.f(current_setting('t.e2'), 'tx_id')::uuid;
  perform pg_temp.record(pg_temp.f(current_setting('t.e2'), 'tx_id'), 'signed', pg_temp.signed(2));
end $d$;
select is(left(pg_temp.entry(3200, 'paid_out', 2000), 9), 'ERR DKL01', 'cash out whose amount is not the one signed is not recorded');

-- the refund of a correction: a signed sale, its signed correction, then the money given back
do $d$
declare v_r text; v_b text; v_c text;
begin
  v_r := pg_temp.f(pg_temp.draft(3300, 301), 'receipt_id');
  v_b := pg_temp.begin_tx(v_r, 238);
  perform pg_temp.record(pg_temp.f(v_b, 'tx_id'), 'signed', pg_temp.signed(3));
  perform pg_temp.fin(3301, v_r, 238);
  v_c := pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_correction_begin_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(3400), v_r, jsonb_build_object('reason', 'returned', 'lines', jsonb_build_array(jsonb_build_object(
      'corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = v_r::uuid), 'quantity', '1')))));
  perform pg_temp.record(pg_temp.f(v_c, 'tx_id'), 'signed', pg_temp.signed(4));
  perform pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(3400), v_r, jsonb_build_object('reason', 'returned', 'lines', jsonb_build_array(jsonb_build_object(
      'corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = v_r::uuid), 'quantity', '1')))));
  perform set_config('t.c', (select r.id::text from public.counter_receipts r where r.corrects_receipt_id = v_r::uuid), false);
end $d$;
select is(left(pg_temp.refund(3500, current_setting('t.c'), 238), 9), 'ERR DKL01', 'money given back at a German till is not recorded unsigned');
select set_config('t.r1', pg_temp.begin_refund(3500, current_setting('t.c'), 238), false);
select is(pg_temp.pay(current_setting('t.r1')), 'TRANSFER CASH -2.38 NULL -2.38', 'the refund is signed as cash out of the drawer');

-- the outage procedure: failed, the refund is recorded
select pg_temp.record(pg_temp.f(current_setting('t.r1'), 'tx_id'), 'failed', '{"reason": "TSE unreachable"}');
select ok(pg_temp.refund(3500, current_setting('t.c'), 238) like '{%', 'with the TSE out of reach, the refund is recorded');
select is((select count(*)::int from public.counter_refunds where request_id = pg_temp.u(3500)), 1, 'once');

-- a transaction is one subject only
select throws_ok(format('insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data,
  transfer_request_id) values (%L, null, 1, %L, ''{}'', %L)', pg_temp.u(101), current_setting('t.till'), pg_temp.u(3900)),
  '23514', null, 'a transfer names its kind');
select * from finish();
rollback;
