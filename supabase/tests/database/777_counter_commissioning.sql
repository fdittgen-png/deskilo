-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4932 (1185): a till is commissioned before it sells, and checked again where it matters. Readiness requires every
-- applicable mandatory operation (an unknown country, a missing registry row: not ready). The evidence that counts is
-- rows per country: France the certificate of the app release and each till's installation id, Germany the TSE
-- certification of the connected TSS and each till's client registration, and a live TSE. A changed release or a
-- replaced TSS makes the evidence stale; an expired one counts for nothing. The owner alone records evidence and
-- grants an exemption, with its basis and expiry; it runs until it expires, then the till falls back. A session opens
-- on a commissioned till only, and keeps the release it opened with; the finalize refuses before anything is numbered.
-- Germany's outage: a failed signature is final with its mark and the start of its outage; past the cutoff (a setting)
-- a new sale is refused until the owner reopens selling with a reason.
-- Rolled back.
begin;
select plan(61);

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
-- what a statement run as the test raises: its code and detail, or none
create or replace function pg_temp.raised(p_sql text) returns text language plpgsql as $f$
declare d text;
begin
  execute p_sql;
  return 'none';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return sqlstate || coalesce(' ' || nullif(d, ''), '');
end
$f$;
-- the readiness of a business as a person reads it (the owner by default), as JSON (a refusal as {"error": ...})
create or replace function pg_temp.ready(p_ws int, p_till text default null, p_release text default null, p_user int default 1) returns jsonb language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_readiness_v1(%L, %L, %L)::text', pg_temp.u(p_ws), p_till, p_release));
  return case when v like '{%' then v::jsonb else jsonb_build_object('error', v) end;
end
$f$;
-- what is missing, kind:reason in order
create or replace function pg_temp.missing(p_ready jsonb) returns text language sql immutable as $f$
  select coalesce(string_agg((e ->> 'kind') || ':' || (e ->> 'reason'), ','), '') from jsonb_array_elements(p_ready #> '{commissioning,missing}') e
$f$;
create or replace function pg_temp.sopen(p_ws int, p_req int, p_till text, p_release text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_session_open_v1(%L, %L, %L, 0, null, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req),
    p_till, p_release))
$f$;
create or replace function pg_temp.evidence(p_user int, p_ws int, p_till text, p_kind text, p_ref text, p_release text default null,
  p_valid date default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_evidence_record_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(p_ws), p_till,
    p_kind, p_ref, p_release, p_valid))
$f$;
create or replace function pg_temp.exempt(p_user int, p_ws int, p_basis text, p_expires timestamptz) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_exemption_grant_v1(%L, %L, %L)::text', pg_temp.u(p_ws), p_basis, p_expires))
$f$;
create or replace function pg_temp.connect(p_tss int, p_env text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_connect_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_tss),
    p_env, '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'))
$f$;
create or replace function pg_temp.till(p_ws int, p_req int, p_name text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_name)), 'till_id')
$f$;
-- a German draft of one bread at the till of the open session
create or replace function pg_temp.de_draft(p_req int) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.u(p_req), jsonb_build_object('source_ref', 'c-' || p_req, 'till_id', current_setting('t.t1'),
      'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(301), 'quantity', '1')))::text)), 'receipt_id')
$f$;
-- its TSE transaction, failed as the edge function records an outage (the service role)
create or replace function pg_temp.de_fail(p_receipt text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_begin_v1(%L, %L, 1, %L::jsonb)::text', pg_temp.u(101), p_receipt,
    '[{"kind": "cash", "amount_minor": 238}]'));
  return public.counter_tse_record_v1(pg_temp.u(101), pg_temp.f(v, 'tx_id')::uuid, 'failed', '{"reason": "TSE unreachable"}')::text;
end
$f$;
create or replace function pg_temp.fin(p_ws int, p_req int, p_receipt text, p_cents bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_finalize_v1(%L, %L, %L, 1, %L::jsonb)::text', pg_temp.u(p_ws), pg_temp.u(p_req),
    p_receipt, format('[{"kind": "cash", "amount_minor": %s}]', p_cents)))
$f$;
-- a cash payment of 10.00 of an invoice, taken by the owner
create or replace function pg_temp.pay(p_ws int, p_req int, p_session text, p_invoice int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, 1000, %L::jsonb)::text', pg_temp.u(p_ws),
    pg_temp.u(p_req), p_session, pg_temp.u(p_invoice), '[{"kind": "cash", "amount_minor": 1000}]'))
$f$;
create or replace function pg_temp.receipt_state(p_receipt text) returns text language sql as $f$
  select r.state || ':' || coalesce(r.number, '-') from public.counter_receipts r where r.id = p_receipt::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'ccom-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Kasse DE', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{"member": ["issueInvoices"]}'),
  (pg_temp.u(102), 'Caisse FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"member": ["issueInvoices", "overrideTillPrice"]}'),
  (pg_temp.u(103), 'Till IE', 'IE', 'EUR', 'Europe/Dublin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(104), 'Caisse libre', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(105), 'Caisse exemptée', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"member": ["issueInvoices", "overrideTillPrice"], "admin": ["issueInvoices", "manageSites"]}'),
  (pg_temp.u(106), 'Caisse existante', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"member": ["issueInvoices", "overrideTillPrice"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(211), pg_temp.u(102), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(212), pg_temp.u(102), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(213), pg_temp.u(103), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(214), pg_temp.u(104), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(215), pg_temp.u(105), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(216), pg_temp.u(105), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(217), pg_temp.u(105), pg_temp.u(3), false, true, 'active'),
  (pg_temp.u(218), pg_temp.u(106), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(219), pg_temp.u(106), pg_temp.u(2), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Regelsatz', 19, 'S', true, 'standard'),
  (pg_temp.u(802), pg_temp.u(102), 'Standard', 20, 'S', true, 'standard'),
  (pg_temp.u(806), pg_temp.u(106), 'Standard', 20, 'S', true, 'standard');
insert into public.services (id, workspace_id, name, price_cents, active) values
  (pg_temp.u(301), pg_temp.u(101), 'Brot', 238, true);
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(104), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, voided_at)
select pg_temp.u(i), pg_temp.u(w), pg_temp.u(m), pg_temp.u(o), 'R-' || i, 'Kurs', '[]', 1000, 'EUR', 'C', 'B', 'O', 'sig', null
  from (values (401, 101, 202, 201), (402, 102, 212, 211), (406, 106, 219, 218)) v(i, w, m, o);
do $d$ begin
  perform set_config('t.t1', pg_temp.till(101, 7001, 'Kasse 1'), false);
  perform set_config('t.t3', pg_temp.till(102, 7003, 'Caisse 1'), false);
  perform set_config('t.t4', pg_temp.till(102, 7004, 'Caisse 2'), false);
  perform set_config('t.t6', pg_temp.till(106, 7006, 'Caisse 6'), false);
  -- these businesses enforce the commissioning (the owner's switch is proved for 106 below)
  perform set_config('deskilo.counter_commissioning_switch', 'on', true);
  insert into public.setting_values (scope, workspace_id, key, value)
  select 'workspace', pg_temp.u(w), 'counter.commissioning_mode', '"enforce"'::jsonb from unnest(array[101, 102, 105]) w;
  perform set_config('deskilo.counter_commissioning_switch', '', true);
end $d$;

-- ── what is mandatory and what counts is data ──
select is((select string_agg(operation || ':' || applies, ',' order by operation) from public.counter_mandatory_operations
            where country_code = '*' and regime = 'register_required'),
  'issue_receipt:always,reconcile_tender:always,settle_invoice:offered',
  'every country needs issuing and reconciling, and settling an invoice wherever the registry offers it');
select is((select string_agg(country_code || ':' || kind || ':' || scope || ':' || binds, ',' order by country_code, kind) from public.counter_evidence_kinds),
  'DE:client_registration:till:tse,DE:tse_certification:business:tse,FR:installation:till:none,FR:release_certificate:business:release',
  'the evidence that counts is rows per country: France the release certificate and the installation, Germany the TSE certification and the client');

-- ── an unknown jurisdiction, a missing registry row ──
select is((select (r ->> 'ready') || ' ' || (select count(*) from jsonb_array_elements(r -> 'operations') e where e ->> 'reason' = 'no_row')::text
                  || ' ' || (r #>> '{commissioning,state}') from (select pg_temp.ready(103) r) x),
  'false 3 not_required', 'a country the registry does not name is not ready: each mandatory operation says it has no row');
select is((select (r ->> 'ready') || ' ' || (r #>> '{commissioning,state}') || ' '
                  || (select e ->> 'mandatory' from jsonb_array_elements(r -> 'operations') e where e ->> 'operation' = 'settle_invoice')
             from (select pg_temp.ready(104) r) x),
  'true not_required true', 'France without the obligation is ready: settling an invoice, offered there as its receipts are, is required and supported');
delete from public.counter_country_operations where country_code = 'FR' and regime = 'none' and operation = 'settle_invoice';
select is((select (r ->> 'ready') || ' ' || (select e ->> 'reason' from jsonb_array_elements(r -> 'operations') e where e ->> 'operation' = 'settle_invoice')
             from (select pg_temp.ready(104) r) x),
  'false no_row', 'a registry missing a mandatory row is not ready, and says which');

-- ── France: the release certificate and each till's installation ──
select is((select (r ->> 'ready') || ' ' || (r #>> '{commissioning,state}') || ' ' || pg_temp.missing(r) from (select pg_temp.ready(102, null, '1.0.0') r) x),
  'false not_commissioned release_certificate:missing', 'a French till under the obligation is not ready without its evidence');
select is((select left(v, 9) || ' ' || (v like '%"not_commissioned"%')::text from (select pg_temp.sopen(102, 7101, current_setting('t.t3'), '1.0.0') v) x),
  'ERR DKL01 true', 'and its session does not open');
select is(left(pg_temp.evidence(2, 102, null, 'release_certificate', 'NF525-1', '1.0.0'), 9), 'ERR DKN01', 'a cashier records no evidence');
select is(left(pg_temp.evidence(1, 102, null, 'tse_certification', 'BSI-1'), 9) || ' ' || left(pg_temp.evidence(1, 102, null, 'release_certificate', 'NF525-1'), 9)
          || ' ' || left(pg_temp.evidence(1, 102, null, 'installation', 'INST-0'), 9),
  'ERR DKL02 ERR DKL02 ERR DKL02', 'evidence the country does not name, a certificate without its release, an installation without its till: refused');
select is(left(pg_temp.evidence(1, 102, current_setting('t.t3'), 'installation', 'INST-3', null, public.workspace_today(pg_temp.u(102)) - 1), 9),
  'ERR DKL02', 'evidence already expired is not recorded');
select is(pg_temp.f(pg_temp.evidence(1, 102, null, 'release_certificate', 'NF525-1', '1.0.0'), 'binding'), '1.0.0',
  'the owner records the certificate of a release: it binds that release');
select is(pg_temp.f(pg_temp.evidence(1, 102, current_setting('t.t3'), 'installation', 'INST-3'), 'kind'), 'installation',
  'and the installation of a till');
select is((select (r ->> 'ready') || ' ' || (r #>> '{commissioning,state}') || ' '
                  || (select string_agg((t ->> 'name') || ':' || (t ->> 'state'), ',' order by t ->> 'name') from jsonb_array_elements(r -> 'tills') t)
             from (select pg_temp.ready(102, null, '1.0.0') r) x),
  'true commissioned Caisse 1:commissioned,Caisse 2:not_commissioned', 'commissioned for that release; each till says what it misses of its own');
select is((select (r ->> 'ready') || ' ' || pg_temp.missing(r) from (select pg_temp.ready(102, null, '1.0.1') r) x),
  'false release_certificate:release_changed', 'a changed build is not the certified one');
select is((select left(v, 9) || ' ' || (v like '%release_changed%')::text from (select pg_temp.sopen(102, 7102, current_setting('t.t3'), '1.0.1') v) x),
  'ERR DKL01 true', 'a session does not open on a release the certificate does not cover');
select is((select left(v, 9) || ' ' || (v like '%"installation"%')::text from (select pg_temp.sopen(102, 7103, current_setting('t.t4'), '1.0.0') v) x),
  'ERR DKL01 true', 'nor on a till without its installation');
do $d$ begin perform set_config('t.s3', pg_temp.f(pg_temp.sopen(102, 7104, current_setting('t.t3'), '1.0.0'), 'session_id'), false); end $d$;
select is((select app_release from public.counter_till_sessions where id = current_setting('t.s3')::uuid), '1.0.0',
  'on the certified release it opens, and keeps the release it opened with');
-- a certificate for another release is recorded meanwhile: the open session's release is no longer covered
do $d$ begin
  perform set_config('t.r3', pg_temp.f(pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(102), pg_temp.u(7105), jsonb_build_object('source_ref', 'fr-1', 'till_id', current_setting('t.t3'), 'lines', jsonb_build_array(jsonb_build_object(
      'description', 'Item', 'quantity', '1', 'unit_price', '12.50', 'supply', 'general',
      'unit', jsonb_build_object('code', 'unit', 'label', 'unit', 'un_ece_code', 'C62'))))::text)), 'receipt_id'), false);
  perform pg_temp.evidence(1, 102, null, 'release_certificate', 'NF525-2', '2.0.0');
end $d$;
select is((select left(v, 9) || ' ' || (v like '%"not_commissioned"%')::text || ' ' || pg_temp.receipt_state(current_setting('t.r3'))
             from (select pg_temp.fin(102, 7106, current_setting('t.r3'), 1250) v) x),
  'ERR DKL01 true draft:-', 'the finalize checks again and refuses before anything is numbered');
select is((select left(v, 9) || ' ' || (v like '%"not_commissioned"%')::text || ' ' || (v like '%"settle_invoice"%')::text || ' '
                  || (select count(*) from public.counter_receipts r where r.workspace_id = pg_temp.u(102) and r.kind = 'payment')
             from (select pg_temp.pay(102, 7107, current_setting('t.s3'), 402) v) x),
  'ERR DKL01 true true 0', 'nor does that till take the payment of an invoice');

-- ── the exemption: the owner's, with its basis and expiry ──
insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id, granted_at)
values (pg_temp.u(105), 'FR', 'certificate requested', now() - make_interval(days => 1), pg_temp.u(215), now() - make_interval(days => 3));
select is((select (r #>> '{commissioning,state}') || ' ' || (r #> '{commissioning}' ? 'exemption_lapsed_at')::text from (select pg_temp.ready(105, null, '1.0.0') r) x),
  'not_commissioned true', 'an exemption past its expiry exempts nothing: the till falls back, and readiness says when it lapsed');
select is(left(pg_temp.exempt(2, 105, 'audit pending', now() + make_interval(days => 2)), 9), 'ERR DKN01', 'a cashier grants no exemption');
select is(left(pg_temp.exempt(1, 105, ' ', now() + make_interval(days => 2)), 9) || ' ' || left(pg_temp.exempt(1, 105, 'audit pending', null), 9)
          || ' ' || left(pg_temp.exempt(1, 105, 'audit pending', now() - make_interval(days => 1)), 9),
  'ERR DKL02 ERR DKL02 ERR DKL02', 'an exemption needs its basis and an expiry still to come');
select is(pg_temp.f(pg_temp.exempt(1, 105, 'NF 525 audit booked for January', now() + make_interval(days => 2)), 'basis'), 'NF 525 audit booked for January',
  'the owner grants one');
select is((select (r ->> 'ready') || ' ' || (r #>> '{commissioning,state}') || ' ' || (r #> '{commissioning}' ? 'exempt_until')::text
             from (select pg_temp.ready(105, null, '1.0.0') r) x),
  'true exempt true', 'while it runs the till is ready, exempt until its date');
select is((select (r #>> '{commissioning,state}') || ' ' || (r #> '{commissioning}' ? 'exempt_until')::text || ' ' || (r #> '{commissioning}' ? 'exemption_basis')::text
                  || ' ' || (r #> '{commissioning}' ? 'evidence')::text || ' ' || (r ->> 'details')
             from (select pg_temp.ready(105, null, '1.0.0', 2) r) x),
  'exempt true false false false', 'a cashier reads the state and its date, never the basis or the evidence');
select is((select (r #>> '{commissioning,exemption_basis}') || ' ' || (r ->> 'details') from (select pg_temp.ready(105, null, '1.0.0', 3) r) x),
  'NF 525 audit booked for January true', 'who manages the sites reads the details');
select is((select count(*)::int from public.counter_exemptions where workspace_id = pg_temp.u(105) and granted_by_member_id = pg_temp.u(215)
             and basis = 'NF 525 audit booked for January'), 1, 'the exemption is recorded with who granted it');
select is(pg_temp.raised(format($q$update public.counter_exemptions set basis = 'other' where workspace_id = %L$q$, pg_temp.u(105))),
  'DKL03 {"reason": "commissioning_kept"}', 'and kept as granted');

-- ── Germany: a live TSE, its certification, each till's client ──
select is((select (r ->> 'ready') || ' ' || pg_temp.missing(r) from (select pg_temp.ready(101) r) x),
  'false tse_connection:tse_disconnected,tse_certification:missing', 'without a TSE a German till is not ready');
do $d$ begin perform pg_temp.connect(901, 'test'); end $d$;
select is(pg_temp.missing(pg_temp.ready(101)), 'tse_connection:tse_test,tse_certification:missing', 'a test TSS commissions nothing');
select is(pg_temp.f(pg_temp.evidence(1, 101, null, 'tse_certification', 'BSI-K-TR-0490-2021'), 'binding'), pg_temp.u(901)::text,
  'the TSE certification binds the TSS it was recorded for');
do $d$ begin perform pg_temp.connect(901, 'live'); end $d$;
select is((select (r ->> 'ready') || ' ' || (r #>> '{commissioning,state}') from (select pg_temp.ready(101) r) x),
  'true commissioned', 'connected live and certified, the business is commissioned');
select is((select left(v, 9) || ' ' || (v like '%tse_client_missing%')::text from (select pg_temp.sopen(101, 7201, current_setting('t.t1')) v) x),
  'ERR DKL01 true', 'a till whose client is not registered does not open');
do $d$ begin
  perform public.counter_tse_client_v1(pg_temp.u(101), current_setting('t.t1')::uuid, pg_temp.u(951), 'client-serial-1');
  perform pg_temp.evidence(1, 101, current_setting('t.t1'), 'client_registration', 'fiskaly client 951');
  perform set_config('t.s1', pg_temp.sopen(101, 7202, current_setting('t.t1')), false);
end $d$;
select is(left(current_setting('t.s1'), 1), '{', 'its client registered, it opens');
do $d$ begin perform pg_temp.connect(902, 'live'); end $d$;
select is((select (r ->> 'ready') || ' ' || pg_temp.missing(r) from (select pg_temp.ready(101) r) x),
  'false tse_certification:tse_replaced', 'a replaced TSS makes its certification stale');
select is(pg_temp.raised(format('select public.counter_require_operation(%L, %L)', pg_temp.u(101), 'issue_receipt')) like 'DKL01 %"not_commissioned"%', true,
  'and a sale is refused before anything is numbered');
do $d$ begin perform pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_disconnect_v1(%L)::text', pg_temp.u(101))); end $d$;
select is(pg_temp.missing(pg_temp.ready(101)),
  'tse_connection:tse_disconnected,tse_certification:tse_replaced', 'a disconnected TSE commissions nothing');
do $d$ begin perform pg_temp.connect(901, 'live'); end $d$;
select is((select (r ->> 'ready') || ' ' || (r #>> '{commissioning,state}') from (select pg_temp.ready(101) r) x),
  'true commissioned', 'the certified TSS connected again, the business is commissioned again');

-- ── the German outage: selling goes on, each receipt marked; past the cutoff, the owner decides ──
do $d$ begin
  perform set_config('t.r1', pg_temp.de_draft(7301), false);
  perform pg_temp.de_fail(current_setting('t.r1'));
  perform set_config('t.f1', pg_temp.fin(101, 7302, current_setting('t.r1'), 238), false);
end $d$;
select is((select (frozen #>> '{tse,state}') || ' ' || (frozen -> 'tse' ? 'outage_started_at')::text from public.counter_receipts where id = current_setting('t.r1')::uuid),
  'failed true', 'the TSE out, the sale is final: its receipt marked failed, with the start of the outage');
select is((select (r ->> 'ready') || ' ' || (r #>> '{outages,0,blocked}') || ' ' || (r ->> 'outage_cutoff_hours') from (select pg_temp.ready(101, current_setting('t.t1')) r) x),
  'true false 48', 'within the cutoff (48 hours by default) the till stays ready');
select is((select (r #> '{outages,0}' ? 'started_at')::text || ' ' || (r #> '{outages,0}' ? 'reason')::text || ' '
                  || (select (o #> '{outages,0}' ? 'reason')::text from (select pg_temp.ready(101, current_setting('t.t1')) o) y)
             from (select pg_temp.ready(101, current_setting('t.t1'), null, 2) r) x),
  'true false true', 'a cashier reads when the outage started, never its reason; the owner does');
update public.counter_tse_outages set started_at = now() - make_interval(hours => 49) where workspace_id = pg_temp.u(101) and ended_at is null;
do $d$ begin
  perform set_config('t.r2', pg_temp.de_draft(7303), false);
  perform pg_temp.de_fail(current_setting('t.r2'));
end $d$;
select is((select left(v, 9) || ' ' || (v like '%tse_outage_cutoff%')::text || ' ' || pg_temp.receipt_state(current_setting('t.r2'))
             from (select pg_temp.fin(101, 7304, current_setting('t.r2'), 238) v) x),
  'ERR DKL01 true draft:-', 'past the cutoff a new sale is refused before it is numbered');
select is((select left(v, 9) || ' ' || (v like '%tse_outage_cutoff%')::text from (select pg_temp.pay(101, 7308, pg_temp.f(current_setting('t.s1'), 'session_id'), 401) v) x),
  'ERR DKL01 true', 'nor is the payment of an invoice taken');
select is((select (r ->> 'ready') || ' ' || (r #>> '{outages,0,blocked}') from (select pg_temp.ready(101, current_setting('t.t1')) r) x),
  'false true', 'and the till says selling stopped');
select is(left(pg_temp.run_as(pg_temp.u(2), format('select public.counter_tse_outage_reopen_v1(%L, %L, %L)::text', pg_temp.u(101),
            (select id from public.counter_tse_outages where workspace_id = pg_temp.u(101) and ended_at is null), 'please')), 9)
          || ' ' || left(pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_outage_reopen_v1(%L, %L, %L)::text', pg_temp.u(101),
            (select id from public.counter_tse_outages where workspace_id = pg_temp.u(101) and ended_at is null), ' ')), 9),
  'ERR DKN01 ERR DKL02', 'the owner alone reopens, and with a reason');
select is((select pg_temp.f(v, 'blocked') || ' ' || (v like '%"reopened_until"%')::text
             from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_outage_reopen_v1(%L, %L, %L)::text', pg_temp.u(101),
                     (select id from public.counter_tse_outages where workspace_id = pg_temp.u(101) and ended_at is null),
                     'provider incident open, ticket 4711')) v) x),
  'false true', 'the owner''s reasoned decision reopens selling for one more period');
select is((select left(pg_temp.fin(101, 7305, current_setting('t.r2'), 238), 1) || ' ' || pg_temp.receipt_state(current_setting('t.r2')) like '{ finalized:%'),
  true, 'and the sale is final');
select is(pg_temp.raised(format($q$update public.counter_tse_reopenings set reason = 'other' where workspace_id = %L$q$, pg_temp.u(101))),
  'DKL03 {"reason": "commissioning_kept"}', 'the decision is kept as recorded');
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'counter.tse_outage_cutoff_hours', '100'::jsonb);
select is((select (r ->> 'outage_cutoff_hours') || ' ' || ((r #>> '{outages,0,cutoff_at}')::timestamptz - (r #>> '{outages,0,started_at}')::timestamptz)::text
             from (select pg_temp.ready(101, current_setting('t.t1')) r) x),
  '100 4 days 04:00:00', 'the cutoff is the business''s setting');

-- ── an existing business after the migration: the commissioning warns, nothing is refused ──
select is((select (r ->> 'ready') || ' ' || (r ->> 'operations_ready') || ' ' || (r ->> 'mode') || ' ' || (r #>> '{commissioning,state}')
             from (select pg_temp.ready(106) r) x),
  'false true warn not_commissioned', 'a business that never commissioned its tills warns by default: not commissioned, its operations ready');
do $d$ begin perform set_config('t.s6', pg_temp.sopen(106, 7601, current_setting('t.t6')), false); end $d$;
select is((select uncommissioned from public.counter_till_sessions where id = pg_temp.f(current_setting('t.s6'), 'session_id')::uuid), true,
  'its till still opens, without a release named, and the session records that it ran uncommissioned');
do $d$ begin
  perform set_config('t.r6', pg_temp.f(pg_temp.run_as(pg_temp.u(2), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text',
    pg_temp.u(106), pg_temp.u(7602), jsonb_build_object('source_ref', 'w-1', 'till_id', current_setting('t.t6'), 'lines', jsonb_build_array(jsonb_build_object(
      'description', 'Item', 'quantity', '1', 'unit_price', '12.50', 'supply', 'general',
      'unit', jsonb_build_object('code', 'unit', 'label', 'unit', 'un_ece_code', 'C62'))))::text)), 'receipt_id'), false);
  perform pg_temp.fin(106, 7603, current_setting('t.r6'), 1250);
end $d$;
select is((select state || ' ' || uncommissioned::text from public.counter_receipts where id = current_setting('t.r6')::uuid), 'finalized true',
  'it sells, and the receipt records that it was made uncommissioned');
select is(pg_temp.f(pg_temp.pay(106, 7608, pg_temp.f(current_setting('t.s6'), 'session_id'), 406), 'due_after_minor'), '0', 'it takes the payment of an invoice too');
select is(left(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text', pg_temp.u(106),
            pg_temp.u(7604), pg_temp.f(current_setting('t.s6'), 'session_id'), 2250, null, null, 0)), 1),
  '{', 'and it closes');
select is(left(pg_temp.run_as(pg_temp.u(2), format('select public.counter_commissioning_mode_set_v1(%L, %L, %L)::text', pg_temp.u(106), 'enforce', '1.0.0')), 9),
  'ERR DKN01', 'a cashier does not switch the enforcement on');
select is((select left(v, 9) || ' ' || (v like '%enforce_not_commissioned%')::text
             from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_commissioning_mode_set_v1(%L, %L, %L)::text', pg_temp.u(106), 'enforce', '1.0.0')) v) x),
  'ERR DKL01 true', 'nor does the owner while evidence is missing: the switch never closes the till');
select is(pg_temp.raised(format($q$insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', %L, 'counter.commissioning_mode', '"enforce"')$q$,
            pg_temp.u(106))) like 'DKL01 %enforce_by_command%', true, 'no settings write turns it on past the owner''s command');
do $d$ begin
  perform pg_temp.evidence(1, 106, null, 'release_certificate', 'NF525-6', '1.0.0');
  perform pg_temp.evidence(1, 106, current_setting('t.t6'), 'installation', 'INST-6');
end $d$;
select is(pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_commissioning_mode_set_v1(%L, %L, %L)::text', pg_temp.u(106), 'enforce', '1.0.0')), 'mode'),
  'enforce', 'with its evidence recorded the owner switches the enforcement on');
select is((select count(*)::int from public.setting_values where workspace_id = pg_temp.u(106) and key = 'counter.commissioning_mode'
             and value = '"enforce"'::jsonb and valid_to is null and changed_by = pg_temp.u(1)), 1, 'the switch is recorded with who made it and when');
do $d$ begin perform pg_temp.evidence(1, 106, null, 'release_certificate', 'NF525-7', '2.0.0'); end $d$;
select is((select left(v, 9) || ' ' || (v like '%"not_commissioned"%')::text from (select pg_temp.sopen(106, 7605, current_setting('t.t6'), '1.0.0') v) x),
  'ERR DKL01 true', 'enforced, a till no longer covered by its evidence does not open');
do $d$ begin
  perform pg_temp.run_as(pg_temp.u(1), format('select public.counter_commissioning_mode_set_v1(%L, %L)::text', pg_temp.u(106), 'warn'));
  perform set_config('t.s7', pg_temp.sopen(106, 7606, current_setting('t.t6'), '1.0.0'), false);
end $d$;
select is(pg_temp.f(current_setting('t.s7'), 'uncommissioned'), 'true', 'switched back to warnings, it opens again, recorded uncommissioned');

select * from finish();
rollback;
