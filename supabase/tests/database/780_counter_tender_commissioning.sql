-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4932 (1185): a card payment asked for at a till (counter_tender_request_v1) is checked against the till's
-- commissioning as a sale is. Where the business enforces the commissioning, a till without its installation evidence
-- asks for no card payment, even in a session opened while it only warned, and a till whose session runs on a release
-- the certificate no longer covers asks for none either; nothing is stored for the refused request. A commissioned till
-- asks for it. Rolled back.
begin;
select plan(6);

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
create or replace function pg_temp.till(p_req int, p_name text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_name)), 'till_id')
$f$;
create or replace function pg_temp.sopen(p_req int, p_till text, p_release text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 0, null, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_till, p_release))
$f$;
create or replace function pg_temp.evidence(p_till text, p_kind text, p_ref text, p_release text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_evidence_record_v1(%L, %L, %L, %L, %L, null)::text', pg_temp.u(101), p_till,
    p_kind, p_ref, p_release))
$f$;
create or replace function pg_temp.draft(p_req int, p_till text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_req), jsonb_build_object('source_ref', 'card-' || p_req, 'till_id', p_till, 'lines', jsonb_build_array(jsonb_build_object(
      'description', 'Item', 'quantity', '1', 'unit_price', '12.50', 'supply', 'general',
      'unit', jsonb_build_object('code', 'unit', 'label', 'unit', 'un_ece_code', 'C62'))))::text)), 'receipt_id')
$f$;
create or replace function pg_temp.card(p_req int, p_receipt text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tender_request_v1(%L, %L, %L, %L, %s)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_receipt, 'card', 1250))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ctcom-1@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Caisse carte', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');

-- one till with its installation and the release certificate; one without its installation, opened while warning
do $d$ begin
  perform set_config('t.t1', pg_temp.till(7001, 'Caisse 1'), false);
  perform set_config('t.t2', pg_temp.till(7002, 'Caisse 2'), false);
  perform pg_temp.evidence(null, 'release_certificate', 'NF525-1', '1.0.0');
  perform pg_temp.evidence(current_setting('t.t1'), 'installation', 'INST-1');
  perform set_config('t.s2', pg_temp.f(pg_temp.sopen(7003, current_setting('t.t2'), '1.0.0'), 'session_id'), false);
  perform set_config('t.s1', pg_temp.f(pg_temp.sopen(7004, current_setting('t.t1'), '1.0.0'), 'session_id'), false);
  perform set_config('t.r1', pg_temp.draft(7005, current_setting('t.t1')), false);
  perform set_config('t.r2', pg_temp.draft(7006, current_setting('t.t2')), false);
  perform set_config('t.r3', pg_temp.draft(7007, current_setting('t.t1')), false);
  -- the business enforces the commissioning from here
  perform set_config('deskilo.counter_commissioning_switch', 'on', true);
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.commissioning_mode', '"enforce"'::jsonb);
  perform set_config('deskilo.counter_commissioning_switch', '', true);
end $d$;
select is((select uncommissioned::text from public.counter_till_sessions where id = current_setting('t.s2')::uuid), 'true',
  'while warning, the till without its installation opened, and its session says it is not commissioned');

select is(pg_temp.f(pg_temp.card(7101, current_setting('t.r1')), 'state'), 'requested', 'enforced, a commissioned till asks for a card payment');

select is((select left(v, 9) || ' ' || (v like '%"not_commissioned"%')::text || ' ' || (v like '%"installation"%')::text
             from (select pg_temp.card(7102, current_setting('t.r2')) v) x),
  'ERR DKL01 true true', 'enforced, the till without its installation asks for none, and says what it misses');
select is((select count(*) from public.counter_tenders t where t.receipt_id = current_setting('t.r2')::uuid), 0::bigint,
  'and nothing is stored for the refused request');

-- a certificate for another release: the open session's release is no longer covered
do $d$ begin perform pg_temp.evidence(null, 'release_certificate', 'NF525-2', '2.0.0'); end $d$;
select is((select left(v, 9) || ' ' || (v like '%"not_commissioned"%')::text from (select pg_temp.card(7103, current_setting('t.r3')) v) x),
  'ERR DKL01 true', 'a session on a release the certificate no longer covers asks for no card payment');
select is((select count(*) from public.counter_tenders t where t.receipt_id = current_setting('t.r3')::uuid), 0::bigint,
  'and stores nothing for it');

select * from finish();
rollback;
