-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4369 (1067): in Germany, under a cash-register obligation, a till sale is final once a TSE signed it, or with its
-- outage recorded (AEAO zu § 146a Nr. 1.14), never unsigned. The owner connects the business's TSS (its secrets in Vault,
-- never read back by a member); the cashier's till asks for the sale's transaction before the finalize, once per draft
-- revision; the edge function (here: the test, as the service role) records what the TSE answered. A signed or a failed
-- transaction is never changed; a failure opens its till's outage and the next signature closes it; the finalize
-- refuses a sale without one, or whose tenders are not what was signed; the frozen receipt carries the TSE block.
-- (1068): the feature counterTseDe sits under till sessions, off by default, in Germany only; the setup levels and the
-- builtin association template name it, the template off.
-- Rolled back.
begin;
select plan(26);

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

-- the connection
select is(left(pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_connect_v1(%L, %L, ''test'', ''{"api_key": "k"}''::jsonb)::text',
  pg_temp.u(101), pg_temp.u(901))), 9), 'ERR DKN01', 'a cashier does not connect the TSE');
select is(pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(901), '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}')), 'secrets_set'),
  '["admin_pin", "api_key", "api_secret"]', 'the owner connects the TSS: the status names the secrets, never their values');
select is((select config::text from public.counter_tse_connections where workspace_id = pg_temp.u(101)),
  '{"api_key": "vault", "admin_pin": "vault", "api_secret": "vault"}', 'the table keeps only the word vault in their place');
select is(public.counter_tse_credentials_resolved(pg_temp.u(101)) ->> 'api_secret', 'secret-1', 'the service role reads the secrets back');
select ok(not has_function_privilege('authenticated', 'public.counter_tse_credentials_resolved(uuid)', 'execute'),
  'no member reads the secrets back');

-- a sale without a TSE transaction is not final
do $d$ begin perform set_config('t.r1', pg_temp.f(pg_temp.draft(1100, 301), 'receipt_id'), false); end $d$;
select is(left(pg_temp.fin(1101, current_setting('t.r1'), 238), 9), 'ERR DKL01', 'a German sale is not final unsigned');

-- the till asks for the sale's transaction: once per draft revision, with what is to be signed
do $d$ begin perform set_config('t.b1', pg_temp.begin_tx(current_setting('t.r1'), 238), false); end $d$;
select is(pg_temp.f(current_setting('t.b1'), 'state') || ' ' || (current_setting('t.b1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_vat_rate,0,vat_rate}')
  || ' ' || (current_setting('t.b1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_vat_rate,0,amount}')
  || ' ' || (current_setting('t.b1')::jsonb #>> '{schema,standard_v1,receipt,amounts_per_payment_type,0,payment_type}'),
  'requested NORMAL 2.38 CASH', 'the transaction signs the amount at 19 % (NORMAL) paid in cash');
select is(pg_temp.f(pg_temp.begin_tx(current_setting('t.r1'), 238), 'tx_id'), pg_temp.f(current_setting('t.b1'), 'tx_id'),
  'asked again, the same transaction: never a second one');
select is(pg_temp.f(pg_temp.record(pg_temp.f(current_setting('t.b1'), 'tx_id'), 'unknown', '{}'), 'state'), 'unknown',
  'a lost answer is unknown');
select is((select state from public.counter_tse_transactions where tx_id = pg_temp.f(current_setting('t.b1'), 'tx_id')::uuid), 'unknown',
  'and is kept unknown until it is read back');
select is(pg_temp.f(pg_temp.record(pg_temp.f(current_setting('t.b1'), 'tx_id'), 'signed', pg_temp.signed(1)), 'number'), '1',
  'read back signed: its number is recorded');

-- signed, the sale is final and its receipt carries the TSE's values as returned
select is(left(pg_temp.fin(1102, current_setting('t.r1'), 238, 'other'), 9), 'ERR DKL01', 'paid otherwise than signed, the sale is refused');
select ok(pg_temp.fin(1103, current_setting('t.r1'), 238) like '{%', 'the sale signed is final');
select is((select (frozen #>> '{tse,number}') || ' ' || (frozen #>> '{tse,signature_counter}') || ' ' || (frozen #>> '{tse,tss_serial_number}')
             from public.counter_receipts where id = current_setting('t.r1')::uuid), '1 101 tss-serial-1',
  'the frozen receipt carries the transaction number, the signature counter and the TSE serial');
select is(left(pg_temp.record(pg_temp.f(current_setting('t.b1'), 'tx_id'), 'failed', '{"reason": "late"}'), 9), 'ERR DKL03',
  'a signed transaction is never changed');

-- what is signed is the whole sale, and what is final is what was signed
do $d$ begin perform set_config('t.r4', pg_temp.f(pg_temp.draft(1400, 301), 'receipt_id'), false); end $d$;
select is(left(pg_temp.begin_tx(current_setting('t.r4'), 100), 9), 'ERR DKL06', 'tenders that do not pay the sale are not signed');
do $d$ begin
  perform set_config('t.b4', pg_temp.begin_tx(current_setting('t.r4'), 238), false);
  -- what was signed is not what the finalize prices (written past the commands, as only a defect could: the test is the owner)
  update public.counter_tse_transactions
     set signed_data = jsonb_set(signed_data, '{amounts_per_vat_rate,0,amount}', '"2.00"')
   where tx_id = pg_temp.f(current_setting('t.b4'), 'tx_id')::uuid;
  perform pg_temp.record(pg_temp.f(current_setting('t.b4'), 'tx_id'), 'signed', pg_temp.signed(4));
end $d$;
select is(left(pg_temp.fin(1401, current_setting('t.r4'), 238), 9), 'ERR DKL01', 'a sale whose VAT amounts are not the ones signed is not final');

-- the outage procedure: a failure is final with its mark, opens the till's outage; the next signature closes it
do $d$ begin
  perform set_config('t.r2', pg_temp.f(pg_temp.draft(1200, 302), 'receipt_id'), false);
  perform set_config('t.b2', pg_temp.begin_tx(current_setting('t.r2'), 119), false);
end $d$;
select is(pg_temp.f(pg_temp.record(pg_temp.f(current_setting('t.b2'), 'tx_id'), 'failed', '{"reason": "TSE unreachable"}'), 'failure'),
  'TSE unreachable', 'the TSE out of reach: the transaction fails with its reason');
select is((select count(*)::int from public.counter_tse_outages where workspace_id = pg_temp.u(101) and ended_at is null), 1,
  'and the till''s outage is open');
do $d$ begin perform set_config('t.f2', pg_temp.fin(1201, current_setting('t.r2'), 119), false); end $d$;
select is(left(current_setting('t.f2'), 1) || ' ' || (select frozen #>> '{tse,state}' from public.counter_receipts where id = current_setting('t.r2')::uuid),
  '{ failed', 'the sale goes on: final, its receipt marked failed');
do $d$ begin
  perform set_config('t.r3', pg_temp.f(pg_temp.draft(1300, 303), 'receipt_id'), false);
  perform set_config('t.b3', pg_temp.begin_tx(current_setting('t.r3'), 95), false);
  perform pg_temp.record(pg_temp.f(current_setting('t.b3'), 'tx_id'), 'signed', pg_temp.signed(3));
end $d$;
select is((select count(*)::int from public.counter_tse_outages where workspace_id = pg_temp.u(101) and ended_at is not null), 1,
  'the next signature closes the outage');

-- the owner disconnects: the secrets leave Vault
do $d$ begin
  perform set_config('t.dc', pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_disconnect_v1(%L)::text', pg_temp.u(101))), false);
end $d$;
select is(pg_temp.f(current_setting('t.dc'), 'connected') || ' ' || (select count(*) from vault.secrets where name like 'counter_tse:' || pg_temp.u(101)::text || ':%')::text,
  'false 0', 'disconnected, no secret of the business is left');

-- 1068: the feature that offers the connection
select is((select parent from public.feature_registry_entries where feature_key = 'counterTseDe'), 'counterTillSessions',
          'the TSE feature sits under till sessions');
select is((select array[default_on::text, countries::text] from public.feature_registry_entries where feature_key = 'counterTseDe'),
          array['false', '{DE}'], 'off by default, and offered in Germany only');
select is(public.setup_level_catalogue()::text like '%"counterTseDe"%', true, 'the setup levels name it');
select is((select configuration #>> '{workspace,feature_flags,counterTseDe}' from public.workspace_templates where key = 'association_fr'),
          'false', 'the builtin association template keeps it off');

select * from finish();
rollback;
