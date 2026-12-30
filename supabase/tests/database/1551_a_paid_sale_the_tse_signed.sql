-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A German sale paid by card: the check before the card counts the missing signature as the only thing left to do, a paid
-- sale that is given back has its transaction cancelled, and a signed one ends without a receipt only where it can never
-- get one. Rolled back.
begin;
select plan(9);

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
create or replace function pg_temp.cards(p_req int, p_receipt text, p_amount int) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(pg_temp.u(1), format('select public.counter_tender_request_v1(%L, %L, %L, ''card'', %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_amount));
begin
  if v not like '{%' then return v; end if;
  return pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_tender_resolve_v1(%L, %L, %L, ''accepted'', ''ref'')::text', pg_temp.u(101), pg_temp.u(p_req + 1), v::jsonb ->> 'tender_id')), 'state');
end
$f$;
create or replace function pg_temp.back(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_end_v1(%L, %L, %L, ''slip'')::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt))
$f$;
create or replace function pg_temp.ways(p_receipt text) returns text language sql as $f$
  select (select coalesce(x #>> '{finish,refusal,code}', 'open') || ' ' || coalesce(x #>> '{give_back,refusal,code}', 'open') || coalesce(' ' || ((x #>> '{give_back,refusal,detail}')::jsonb ->> 'waits_for'), '')
            from jsonb_array_elements(v.a::jsonb -> 'receipts') x where x ->> 'receipt_id' = p_receipt)
    from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_hanging_receipts_v1(%L)::text', pg_temp.u(101))) a) v
$f$;
create or replace function pg_temp.sign(n int, p_receipt text, p_kind text, p_amount int) returns text language plpgsql as $f$
declare v text := pg_temp.pay(p_receipt, 1, format('[{"kind": "%s", "amount_minor": %s}]', p_kind, p_amount));
begin
  return pg_temp.record((select t.tx_id::text from public.counter_tse_transactions t where t.receipt_id = p_receipt::uuid), 'signed', pg_temp.signed(n));
end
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

insert into public.services (id, workspace_id, name, price_cents, active) values (pg_temp.u(303), pg_temp.u(101), 'Zehnerkarte', 238, true);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency, catalogue_item_id)
values (pg_temp.u(951), pg_temp.u(101), 'session_pass', 'Zehn Stunden', 10, 180, 238, 'EUR', pg_temp.u(303));
update public.workspaces set feature_flags = feature_flags || '{"sessions": true, "sessionPasses": true, "invoiceCreditNotes": true}' where id = pg_temp.u(101);
do $d$ begin
  perform pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(901), '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'));
end $d$;


-- asked first: the signature comes last and is not asked yet, everything else is
select set_config('t.a', pg_temp.f(pg_temp.draft(1100, array[301]), 'receipt_id'), false);
select is(pg_temp.cards(1101, current_setting('t.a'), 238), 'accepted', 'a sale that only waits for its signature is asked for');
select set_config('t.b', pg_temp.f(pg_temp.draft(1110, array[303]), 'receipt_id'), false);
select is(left(pg_temp.cards(1111, current_setting('t.b'), 238), 9), 'ERR DKO07', 'a pass without its holder is refused before the card, though it is handed out after the signature');

-- unsigned: both ways are open, and giving back cancels the transaction
select is(pg_temp.ways(current_setting('t.a')), 'open open', 'before the signature both ways are open');
select is(pg_temp.f(pg_temp.back(1120, current_setting('t.a')), 'state') || ' ' || pg_temp.txs(current_setting('t.a')), 'ended requested:cancelled', 'the transaction of an ended draft is cancelled as that of a sale cancelled before its payment');

-- signed: finished, not ended
select set_config('t.c', pg_temp.f(pg_temp.draft(1130, array[301]), 'receipt_id'), false);
do $d$ begin perform pg_temp.cards(1131, current_setting('t.c'), 238); perform pg_temp.sign(1, current_setting('t.c'), 'card', 238); end $d$;
select is(pg_temp.ways(current_setting('t.c')) || ' ' || left(pg_temp.back(1133, current_setting('t.c')), 9), 'open DKL03 ERR DKL03', 'a signed sale is finished, not ended');
update public.counter_till_sessions set state = 'closed', closed_at = now(), closed_by_member_id = pg_temp.u(201), counted_minor = 10000, expected_minor = 10000, difference_minor = 0 where id = current_setting('t.session')::uuid;
select is(pg_temp.ways(current_setting('t.c')), 'DKL12 DKL03 DKL12', 'while the till is closed it says what it waits for and stays a sale to be finished');
do $d$ begin perform set_config('t.session', pg_temp.f(pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
  pg_temp.u(101), pg_temp.u(7003), current_setting('t.till'))), 'session_id'), false); end $d$;
select is(left(pg_temp.fin(1134, current_setting('t.c'), 1, '[]'), 1), '{', 'and is finished when the till is open again');

-- signed, and its source got a receipt another way: it can never be finished, so it ends
select set_config('t.e', pg_temp.f(pg_temp.draft(1140, array[301]), 'receipt_id'), false);
do $d$ begin perform pg_temp.cards(1141, current_setting('t.e'), 238); perform pg_temp.sign(2, current_setting('t.e'), 'card', 238); end $d$;
alter table public.counter_receipts disable trigger counter_receipts_frozen;
update public.counter_receipts set source_ref = 'life-1140' where id = current_setting('t.c')::uuid;
alter table public.counter_receipts enable trigger counter_receipts_frozen;
select is(pg_temp.ways(current_setting('t.e')) || ' ' || pg_temp.f(pg_temp.back(1143, current_setting('t.e')), 'state') || ' ' || pg_temp.txs(current_setting('t.e')), 'DKL04 open ended signed:-', 'a signed sale whose source has a receipt is given back, and its signature stays on record');

-- signed for other amounts than the card paid
select set_config('t.g', pg_temp.f(pg_temp.draft(1150, array[301]), 'receipt_id'), false);
do $d$ begin perform pg_temp.cards(1151, current_setting('t.g'), 238); perform pg_temp.sign(3, current_setting('t.g'), 'cash', 238); end $d$;
select is(pg_temp.ways(current_setting('t.g')), 'DKL01 open', 'nor can one signed as paid another way than it was');

select * from finish();
rollback;
