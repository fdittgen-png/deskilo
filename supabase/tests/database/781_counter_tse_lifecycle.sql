-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4931 (1188): a German sale's TSE transaction begins with the first line of its basket, keeps one provider identity
-- through every change, and ends with exactly one outcome: signed, failed in an outage, or cancelled. Once the payment
-- is asked the basket waits for the outcome; a signed sale is finalized as signed; a cancellation, an emptied basket and
-- a session that closes mark the open transaction for its cancellation, which the sweep lists; the finalize freezes when
-- the start was recorded. The edge function's calls are made here as the service role.
-- Rolled back.
begin;
select plan(29);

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
-- a draft of the items [p_items] (301 Brot at 2.38, 302 Brötchen at 1.19), new or the next revision of [p_receipt]
create or replace function pg_temp.draft(p_req int, p_items int[], p_receipt text default null, p_rev int default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_receipt, p_rev, jsonb_build_object('source_ref', 'life-' || p_req, 'till_id', current_setting('t.till'),
      'lines', coalesce((select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(i), 'quantity', '1')) from unnest(p_items) i), '[]'::jsonb))::text))
$f$;
create or replace function pg_temp.pay(p_receipt text, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_begin_v1(%L, %L, %s, %L::jsonb)::text', pg_temp.u(101), p_receipt, p_rev, p_tenders))
$f$;
create or replace function pg_temp.life(p_receipt text, p_action text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_lifecycle_v1(%L, %L, %L)::text', pg_temp.u(101), p_receipt, p_action))
$f$;
create or replace function pg_temp.fin(p_req int, p_receipt text, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_receipt, p_rev, p_tenders))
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
create or replace function pg_temp.txs(p_receipt text) returns text language sql as $f$
  select coalesce(string_agg(t.state || ':' || coalesce(t.close_reason, '-'), ' ' order by t.created_datetime, t.draft_revision), '')
    from public.counter_tse_transactions t where t.receipt_id = p_receipt::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ctsel-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Bäckerei Lebenslauf', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}',
   '{"member": ["issueInvoices"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Regelsatz', 19, 'S', true, 'standard');
insert into public.services (id, workspace_id, name, price_cents, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Brot', 238, true),
  (pg_temp.u(302), pg_temp.u(101), 'Brötchen', 119, true);
do $d$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(7001), 'Kasse 1')), 'till_id'), false);
  perform set_config('t.session', pg_temp.f(pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7002), current_setting('t.till'))), 'session_id'), false);
end $d$;

-- no TSE connected: a draft starts nothing
do $d$ begin perform set_config('t.r0', pg_temp.draft(1000, array[301]), false); end $d$;
select is((current_setting('t.r0')::jsonb ? 'tse')::text || ' ' || pg_temp.txs(pg_temp.f(current_setting('t.r0'), 'receipt_id')), 'false ',
  'without a connected TSE a draft starts no transaction');
do $d$ begin
  perform pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(901), '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'));
end $d$;

-- the start: the first line of the basket
do $d$ begin perform set_config('t.d1', pg_temp.draft(1100, array[301]), false); end $d$;
select is(current_setting('t.d1')::jsonb #>> '{tse,action}', 'sync', 'the first line starts the sale''s transaction: the till syncs it');
select is((select state || ' ' || provider_revision || ' ' || (started_at is not null)::text || ' ' || (tendered_at is null)::text || ' ' || draft_revision
             from public.counter_tse_transactions where receipt_id = pg_temp.f(current_setting('t.d1'), 'receipt_id')::uuid),
  'requested 0 true true 1', 'its identity and the time of its start are kept from the first line, before any payment');
select is((select tx_id::text from public.counter_tse_transactions where receipt_id = pg_temp.f(current_setting('t.d1'), 'receipt_id')::uuid),
  current_setting('t.d1')::jsonb #>> '{tse,tx_id}', 'the draft names the transaction it started');

-- the provider starts it, the basket changes: the same transaction is updated
select is(pg_temp.f(pg_temp.record(current_setting('t.d1')::jsonb #>> '{tse,tx_id}', 'active', '{"revision": 1}'), 'provider_revision'), '1',
  'the TSE holds it ACTIVE at revision 1');
do $d$ begin perform set_config('t.d1b', pg_temp.draft(1101, array[301, 302], pg_temp.f(current_setting('t.d1'), 'receipt_id'), 1), false); end $d$;
select is((current_setting('t.d1b')::jsonb #>> '{tse,tx_id}') || ' ' || (current_setting('t.d1b')::jsonb #>> '{tse,action}'),
  (current_setting('t.d1')::jsonb #>> '{tse,tx_id}') || ' sync', 'a change of the basket updates the same transaction, never a second one');
select is((select count(*)::text || ' ' || max(draft_revision) || ' ' || max(signed_data #>> '{amounts_per_vat_rate,0,amount}')
             from public.counter_tse_transactions where receipt_id = pg_temp.f(current_setting('t.d1'), 'receipt_id')::uuid),
  '1 2 3.57', 'one transaction, at the draft''s revision, with the basket as it is now');
select is(pg_temp.f(pg_temp.record(current_setting('t.d1')::jsonb #>> '{tse,tx_id}', 'active', '{"revision": 1}'), 'provider_revision'), '1',
  'a late answer of an earlier revision never moves the provider''s revision back');
select is(pg_temp.f(pg_temp.record(current_setting('t.d1')::jsonb #>> '{tse,tx_id}', 'active', '{"revision": "x"}'), 'provider_revision'), 'ERR DKL02',
  'a provider revision is a whole number');

-- the payment: split tender, one call; it finishes the same transaction
do $d$ begin
  perform set_config('t.p1', pg_temp.pay(pg_temp.f(current_setting('t.d1'), 'receipt_id'), 2,
    '[{"kind": "cash", "amount_minor": 157}, {"kind": "card", "amount_minor": 200}]'), false);
end $d$;
select is(pg_temp.f(current_setting('t.p1'), 'tx_id') || ' ' || pg_temp.f(current_setting('t.p1'), 'provider_revision') || ' '
          || (current_setting('t.p1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_payment_type,0,payment_type}') || ' '
          || (current_setting('t.p1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_payment_type,1,payment_type}'),
  (current_setting('t.d1')::jsonb #>> '{tse,tx_id}') || ' 1 CASH NON_CASH',
  'the payment finishes the transaction the first line started, after the provider''s revision, with every tender');
select is(left(pg_temp.draft(1102, array[301], pg_temp.f(current_setting('t.d1'), 'receipt_id'), 2), 9) || ' '
          || (pg_temp.draft(1102, array[301], pg_temp.f(current_setting('t.d1'), 'receipt_id'), 2) like '%tse_paying%')::text,
  'ERR DKL03 true', 'once the payment is asked, the basket waits for the outcome');
select is(pg_temp.f(pg_temp.pay(pg_temp.f(current_setting('t.d1'), 'receipt_id'), 2, '[{"kind": "cash", "amount_minor": 357}]'), 'tx_id'),
  pg_temp.f(current_setting('t.p1'), 'tx_id'), 'asked again, the same transaction and the tenders first asked');

-- the cancellation before the tender is final: the sale goes on with a new transaction
do $d$ begin perform set_config('t.c1', pg_temp.life(pg_temp.f(current_setting('t.d1'), 'receipt_id'), 'cancel'), false); end $d$;
select is(pg_temp.f(current_setting('t.c1'), 'closing') || ' ' || pg_temp.txs(pg_temp.f(current_setting('t.d1'), 'receipt_id')),
  'true requested:cancelled', 'the cashier cancels: the transaction is marked for its cancellation at the TSE');
select is(pg_temp.f(pg_temp.record(pg_temp.f(current_setting('t.c1'), 'tx_id'), 'cancelled', '{"revision": 3, "number": 7}'), 'state')
          || ' ' || pg_temp.txs(pg_temp.f(current_setting('t.d1'), 'receipt_id')),
  'cancelled cancelled:cancelled', 'the TSE cancelled it: its one outcome is recorded with the TSE''s answer');
select is(left(pg_temp.record(pg_temp.f(current_setting('t.c1'), 'tx_id'), 'signed', pg_temp.signed(9)), 9), 'ERR DKL03',
  'a cancelled transaction is never signed afterwards');
do $d$ begin perform set_config('t.d1c', pg_temp.draft(1103, array[302], pg_temp.f(current_setting('t.d1'), 'receipt_id'), 2), false); end $d$;
select is(((current_setting('t.d1c')::jsonb #>> '{tse,tx_id}') <> pg_temp.f(current_setting('t.c1'), 'tx_id'))::text || ' '
          || pg_temp.txs(pg_temp.f(current_setting('t.d1'), 'receipt_id')),
  'true cancelled:cancelled requested:-', 'the basket changed after the cancellation: a new transaction starts');

-- signed: the sale is finalized as signed, its receipt says when the start was recorded
do $d$
declare v_r text := pg_temp.f(current_setting('t.d1'), 'receipt_id'); v_p text;
begin
  v_p := pg_temp.pay(v_r, 3, '[{"kind": "cash", "amount_minor": 119}]');
  perform pg_temp.record(pg_temp.f(v_p, 'tx_id'), 'signed', pg_temp.signed(1) || '{"revision": 2}');
end $d$;
select is(left(pg_temp.draft(1104, array[301], pg_temp.f(current_setting('t.d1'), 'receipt_id'), 3), 9) || ' '
          || (pg_temp.draft(1104, array[301], pg_temp.f(current_setting('t.d1'), 'receipt_id'), 3) like '%tse_final%')::text,
  'ERR DKL03 true', 'a signed sale is not changed: it is finalized as it was signed');
select ok(pg_temp.fin(1105, pg_temp.f(current_setting('t.d1'), 'receipt_id'), 3, '[{"kind": "cash", "amount_minor": 119}]') like '{%',
  'the signed sale is final');
select is((select (frozen #>> '{tse,number}') || ' ' || (frozen -> 'tse' ? 'start_recorded_at')::text
             from public.counter_receipts where id = pg_temp.f(current_setting('t.d1'), 'receipt_id')::uuid),
  '1 true', 'its receipt carries the TSE''s number and when the start was recorded');

-- an emptied basket (the server keeps no empty draft: the till says so) marks its transaction for the cancellation
do $d$ begin
  perform set_config('t.d2', pg_temp.draft(1200, array[301]), false);
  perform set_config('t.d2b', pg_temp.life(pg_temp.f(current_setting('t.d2'), 'receipt_id'), 'emptied'), false);
end $d$;
select is(pg_temp.f(current_setting('t.d2b'), 'closing') || ' ' || pg_temp.txs(pg_temp.f(current_setting('t.d2'), 'receipt_id')),
  'true requested:emptied', 'the basket emptied: the transaction is marked for its cancellation, with its reason');

-- a sweep noted when it tried to close a transaction: that is no change of the sale, which goes on with a new transaction
do $d$
declare v_r text := pg_temp.f(pg_temp.draft(1250, array[301]), 'receipt_id');
begin
  perform set_config('t.d4', v_r, false);
  perform pg_temp.life(v_r, 'emptied');
  perform pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_sweep_v1(%L)::text', pg_temp.u(101)));
  perform pg_temp.draft(1251, array[302], v_r, 1);
end $d$;
select is(pg_temp.txs(current_setting('t.d4')) || ' ' ||
    (select string_agg((t.close_tried_at is not null)::text, ' ' order by t.draft_revision) from public.counter_tse_transactions t
      where t.receipt_id = current_setting('t.d4')::uuid),
  'requested:emptied requested:- true false', 'a basket filled again after a sweep tried the old transaction starts a new one, not marked');
do $d$ begin
  perform pg_temp.life(current_setting('t.d4'), 'emptied');
  perform pg_temp.record(t.tx_id::text, 'cancelled', '{"never_started": true}') from public.counter_tse_transactions t
    where t.receipt_id = current_setting('t.d4')::uuid;
end $d$;

-- interrupted, then the session closes: the sale left as a draft is closed out
do $d$ begin perform set_config('t.d3', pg_temp.draft(1300, array[302]), false); end $d$;
select is(pg_temp.f(pg_temp.life(pg_temp.f(current_setting('t.d3'), 'receipt_id'), 'sync'), 'closing'), 'false',
  'an interrupted sale keeps its transaction open');
-- counted as expected: no difference, so no reason from the business's list
do $d$ begin
  perform set_config('t.closed', pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_close_v1(%L, %L, %L, %s, null::jsonb, null, 0)::text',
    pg_temp.u(101), pg_temp.u(7003), current_setting('t.session'),
    public.counter_session_cash(current_setting('t.session')::uuid) ->> 'expected_minor')), false);
end $d$;
select is(left(current_setting('t.closed'), 1) || ' ' || pg_temp.txs(pg_temp.f(current_setting('t.d3'), 'receipt_id')), '{ requested:session_closed',
  'the session closes: the sale left as a draft has its transaction marked for the cancellation');
select is((select string_agg(e ->> 'receipt_id', ' ' order by e ->> 'receipt_id')
             from jsonb_array_elements(pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_sweep_v1(%L)::text', pg_temp.u(101)))::jsonb -> 'pending') e),
  (select string_agg(x, ' ' order by x) from unnest(array[pg_temp.f(current_setting('t.d2'), 'receipt_id'), pg_temp.f(current_setting('t.d3'), 'receipt_id')]) x),
  'the sweep lists every transaction waiting for its cancellation at the TSE');
select is((select (s ->> 'open_transactions') || ' ' || (s ->> 'closing_transactions')
             from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_status_v1(%L)::text', pg_temp.u(101)))::jsonb s) x),
  '0 2', 'the status counts the open transactions and those waiting for their cancellation');
select is(pg_temp.f(pg_temp.life(pg_temp.u(999)::text, 'sync'), 'state'), 'none', 'a sale without a transaction has none to sync');
select is(left(pg_temp.life(pg_temp.f(current_setting('t.d3'), 'receipt_id'), 'pause'), 9), 'ERR DKL02', 'a transaction is synced or cancelled with its reason, nothing else');

-- who may call what
select ok(not has_function_privilege('authenticated', 'public.counter_tse_lifecycle_touch(uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.counter_tse_tx_brief(public.counter_tse_transactions)', 'execute'),
  'the lifecycle''s internals are no member''s call');
select ok(has_function_privilege('authenticated', 'public.counter_tse_lifecycle_v1(uuid, uuid, text)', 'execute')
          and not has_function_privilege('anon', 'public.counter_tse_sweep_v1(uuid, int)', 'execute'),
  'the cashier asks for the lifecycle and the sweep; nobody signed out does');

select * from finish();
rollback;
