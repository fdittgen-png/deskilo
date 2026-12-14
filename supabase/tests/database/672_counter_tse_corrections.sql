-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4611 (1070): in Germany, under a cash-register obligation, a correction of a till sale is signed by the TSE like a
-- sale: its own transaction (receipt type RECEIPT, the amounts per VAT rate it credits, negative, computed by the server),
-- asked by the cashier once per correction request, keeping the original and its till. The correction refuses without a
-- signed or failed transaction, or when what was signed is not what it credits; signed, it is final and carries the TSE
-- block; failed (the outage procedure), it is final with the failure. Rolled back.
begin;
select plan(13);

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


create function pg_temp.sold(p_req int, p_item int, p_cents bigint, p_n int) returns text language plpgsql as $f$
declare v_r text; v_b text;
begin
  v_r := pg_temp.f(pg_temp.draft(p_req, p_item), 'receipt_id');
  v_b := pg_temp.begin_tx(v_r, p_cents);
  perform pg_temp.record(pg_temp.f(v_b, 'tx_id'), 'signed', pg_temp.signed(p_n));
  perform pg_temp.fin(p_req + 1, v_r, p_cents);
  return v_r;
end
$f$;
-- the correction of the whole of [p_receipt]'s one line, as the cashier asks it
create function pg_temp.body(p_receipt text) returns jsonb language sql as $f$
  select jsonb_build_object('reason', 'returned', 'lines', jsonb_build_array(jsonb_build_object(
    'corrects_line_id', (select l.id from public.counter_receipt_lines l where l.receipt_id = p_receipt::uuid), 'quantity', '1')))
$f$;
create function pg_temp.correct(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, pg_temp.body(p_receipt)))
$f$;
create function pg_temp.begin_correction(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_correction_begin_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, pg_temp.body(p_receipt)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(901), '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'));
select set_config('t.s1', pg_temp.sold(2100, 301, 238, 1), false);

-- the operation is served by the TSE now
select is((select outcome || ' ' || adapter from public.counter_country_operations
            where country_code = 'DE' and regime = 'register_required' and operation = 'correct_receipt'),
  'supported fiskaly_sign_de_v2', 'a German correction under the register obligation is served by the TSE');

-- unsigned, the correction is not made, and nothing is kept
select is(left(pg_temp.correct(2200, current_setting('t.s1')), 9), 'ERR DKL01', 'a German correction is not final unsigned');
select is((select count(*)::int from public.counter_receipts where corrects_receipt_id = current_setting('t.s1')::uuid), 0,
  'and no correction is written');

-- the cashier asks for its transaction: what it credits, negative, at 19 %, once per request
select set_config('t.c1', pg_temp.begin_correction(2200, current_setting('t.s1')), false);
select is(pg_temp.f(current_setting('t.c1'), 'state') || ' ' || (current_setting('t.c1')::jsonb #>> '{schema,standard_v1,receipt,receipt_type}')
  || ' ' || (current_setting('t.c1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_vat_rate,0,vat_rate}')
  || ' ' || (current_setting('t.c1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_vat_rate,0,amount}'),
  'requested RECEIPT NORMAL -2.38', 'the correction''s transaction signs what it credits, negative');
select is(pg_temp.f(current_setting('t.c1'), 'corrects'), current_setting('t.s1'), 'and keeps the original it corrects');
select is(pg_temp.f(pg_temp.begin_correction(2200, current_setting('t.s1')), 'tx_id'), pg_temp.f(current_setting('t.c1'), 'tx_id'),
  'asked again for the same request, the same transaction');
select is((select count(*)::int from public.counter_tse_transactions where correction_request_id = pg_temp.u(2200)), 1,
  'and never a second one');

-- signed, the correction is final and carries the TSE block
select pg_temp.record(pg_temp.f(current_setting('t.c1'), 'tx_id'), 'signed', pg_temp.signed(2));
select ok(pg_temp.correct(2200, current_setting('t.s1')) like '{%', 'signed, the correction is final');
select is((select (frozen #>> '{tse,state}') || ' ' || (frozen #>> '{tse,number}') || ' ' || (frozen #>> '{corrects,receipt_id}')
             from public.counter_receipts where corrects_receipt_id = current_setting('t.s1')::uuid),
  'signed 2 ' || current_setting('t.s1'), 'its receipt carries the transaction and cites the original');

-- what is signed must be what the correction credits
do $d$ begin
  perform set_config('t.s2', pg_temp.sold(2300, 302, 119, 3), false);
  perform set_config('t.c2', pg_temp.begin_correction(2400, current_setting('t.s2')), false);
  -- written past the commands, as only a defect could: the test is the owner
  update public.counter_tse_transactions set signed_data = jsonb_set(signed_data, '{amounts_per_vat_rate,0,amount}', '"-1.00"')
   where tx_id = pg_temp.f(current_setting('t.c2'), 'tx_id')::uuid;
  perform pg_temp.record(pg_temp.f(current_setting('t.c2'), 'tx_id'), 'signed', pg_temp.signed(4));
end $d$;
select is(left(pg_temp.correct(2400, current_setting('t.s2')), 9), 'ERR DKL01', 'a correction whose amounts are not the ones signed is not final');

-- the outage procedure: a failed transaction makes the correction final with its mark
do $d$ begin
  perform set_config('t.s3', pg_temp.sold(2500, 303, 95, 5), false);
  perform set_config('t.c3', pg_temp.begin_correction(2600, current_setting('t.s3')), false);
  perform pg_temp.record(pg_temp.f(current_setting('t.c3'), 'tx_id'), 'failed', '{"reason": "TSE unreachable"}');
end $d$;
select ok(pg_temp.correct(2600, current_setting('t.s3')) like '{%', 'with the TSE out of reach, the correction is final');
select is((select frozen #>> '{tse,state}' from public.counter_receipts where corrects_receipt_id = current_setting('t.s3')::uuid),
  'failed', 'its receipt marked failed');

-- a transaction is a sale's or a correction's, never both nor neither
select throws_ok(format('insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data)
  values (%L, null, 1, %L, ''{}'')', pg_temp.u(101), current_setting('t.till')), '23514', null, 'a transaction with neither a sale nor a correction is refused');
select * from finish();
rollback;
