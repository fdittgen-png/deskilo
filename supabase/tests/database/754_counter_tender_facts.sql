-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4971 (1156): a tender keeps what it was beside what it counts. A cash tender keeps the cash given and the change, the
-- change exactly what is over and never counted; cash given short of the tender, or with a tender that is not cash, is
-- refused before a number is drawn; a tender without it is taken as before. A card tender keeps what was authorised beside
-- what it captured (its amount): an authorised amount below the capture, or on a refused answer, is refused, and above it
-- the difference is released. The receipt's gross is the same however the money was handed over; a replay records
-- nothing twice; the table holds the rules on a direct write; an offline sale's tender carries its cash given. Rolled back.
begin;
select plan(17);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.draft(p_user int, p_ws int, p_req int, p_receipt uuid, p_rev int, p_body text, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_receipt, p_rev, p_body), p_delegated)
$f$;
create or replace function pg_temp.fin(p_user int, p_ws int, p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
create or replace function pg_temp.corr(p_user int, p_ws int, p_req int, p_orig uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), p_orig, p_body))
$f$;
create or replace function pg_temp.line(p_desc text, p_qty text, p_price text, p_extra text default '') returns text language sql as $f$
  select format('{"description": "%s", "quantity": "%s", "unit_price": "%s", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}%s}', p_desc, p_qty, p_price, p_extra)
$f$;
create or replace function pg_temp.seq() returns text language sql stable as $f$
  select coalesce((select next_value::text from public.number_sequences where workspace_id = pg_temp.u(101) and journal = 'receipt'), 'none')
$f$;
create or replace function pg_temp.treq(p_user int, p_req int, p_receipt uuid, p_amount bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_tender_request_v1(%L, %L, %L, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, 'card', p_amount))
$f$;
create or replace function pg_temp.tres(p_user int, p_req int, p_tender uuid, p_outcome text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_tender_resolve_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_tender, p_outcome, 'prov-' || p_req))
$f$;
create or replace function pg_temp.trec(p_user int, p_req int, p_tender uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_tender_reconcile_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_tender))
$f$;
create or replace function pg_temp.refund(p_user int, p_req int, p_correction uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_refund_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_correction, p_body))
$f$;
create or replace function pg_temp.newdraft(p_req int, p_ref text) returns text language sql as $f$
  select pg_temp.f(pg_temp.draft(1, 101, p_req, null, null, '{"source_ref": "' || p_ref || '", "lines": [' || pg_temp.line('Haircut', '1', '12.00') || ']}'), 'receipt_id')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cproducer-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Counter FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{"member": ["issueInvoices"]}'),
  (pg_temp.u(102), 'Counter IT', 'IT', 'EUR', 'Europe/Rome', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(103), 'Counter JP', 'FR', 'JPY', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}'),
  (pg_temp.u(104), 'Counter KW', 'FR', 'KWD', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + w), pg_temp.u(100 + w), pg_temp.u(1), true, true, 'active' from generate_series(1, 4) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(299), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
select pg_temp.u(800 + w), pg_temp.u(100 + w), 'Standard', 20, 'S', true, 'standard' from generate_series(1, 4) w;
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u(100 + w), 'counter.fiscal_obligation', '"none"'::jsonb from generate_series(1, 4) w;
-- another business, with its own owner: its people have no say in this one
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(4), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cother-4@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions)
values (pg_temp.u(105), 'Counter other', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(205), pg_temp.u(105), pg_temp.u(4), true, true, 'active');
create or replace function pg_temp.tauth(p_req int, p_tender uuid, p_outcome text, p_authorized bigint) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tender_resolve_v1(%L, %L, %L, %L, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_tender, p_outcome, 'prov-' || p_req, p_authorized))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── cash: given and change kept, the change never counted ──
select set_config('t.a', pg_temp.newdraft(1101, 'f-1'), false);
select is(pg_temp.f(pg_temp.fin(1, 101, 1102, current_setting('t.a')::uuid, 1, '[{"kind": "cash", "amount_minor": 1200, "cash_given_minor": 2000}]'), 'number') is not null, true, 'a sale paid with 20.00 for 12.00 is finalized');
select is((select amount_minor || '/' || cash_given_minor || '/' || change_minor from public.counter_tenders where receipt_id = current_setting('t.a')::uuid), '1200/2000/800', 'its tender keeps 12.00 taken, 20.00 given and 8.00 change');
select is((select frozen #>> '{totals,gross_minor}' from public.counter_receipts where id = current_setting('t.a')::uuid), '1200', 'the gross is the sale''s, not the cash handed over');
select is(pg_temp.f(pg_temp.fin(1, 101, 1102, current_setting('t.a')::uuid, 1, '[{"kind": "cash", "amount_minor": 1200, "cash_given_minor": 2000}]'), 'replayed'), 'true', 'the same request again is a replay');
select is((select count(*)::int from public.counter_tenders where receipt_id = current_setting('t.a')::uuid), 1, 'and records no second tender');

-- refusals, before a number is drawn
select set_config('t.b', pg_temp.newdraft(1111, 'f-2'), false);
select set_config('t.seq', pg_temp.seq(), false);
select is(pg_temp.fin(1, 101, 1112, current_setting('t.b')::uuid, 1, '[{"kind": "cash", "amount_minor": 1200, "cash_given_minor": 1000}]'), 'ERR DKL06 cash_given', 'cash given short of the tender is refused');
select is(pg_temp.fin(1, 101, 1113, current_setting('t.b')::uuid, 1, '[{"kind": "other", "amount_minor": 1200, "cash_given_minor": 1200}]'), 'ERR DKL06 cash_given', 'cash given with a tender that is not cash is refused');
select is(pg_temp.seq(), current_setting('t.seq'), 'and no number was drawn');
select is(pg_temp.f(pg_temp.fin(1, 101, 1114, current_setting('t.b')::uuid, 1, '[{"kind": "cash", "amount_minor": 1200}]'), 'number') is not null, true, 'a cash tender without the cash given is taken as before');
select is((select coalesce(cash_given_minor::text, 'none') || '/' || coalesce(change_minor::text, 'none') from public.counter_tenders where receipt_id = current_setting('t.b')::uuid), 'none/none', 'and keeps no cash facts');

-- ── card: authorised beside captured ──
select set_config('t.c', pg_temp.newdraft(1121, 'f-3'), false);
select set_config('t.t1', pg_temp.treq(1, 1122, current_setting('t.c')::uuid, 1200), false);
select is(pg_temp.tauth(1123, pg_temp.f(current_setting('t.t1'), 'tender_id')::uuid, 'accepted', 1000), 'ERR DKL06 authorized', 'an authorised amount below the capture is refused');
select is(pg_temp.f(pg_temp.tauth(1124, pg_temp.f(current_setting('t.t1'), 'tender_id')::uuid, 'accepted', 1500), 'authorized_minor'), '1500', 'an authorisation of 15.00 for a capture of 12.00 is kept');
select is(pg_temp.f(pg_temp.fin(1, 101, 1125, current_setting('t.c')::uuid, 1, format('[{"tender_id": "%s"}]', pg_temp.f(current_setting('t.t1'), 'tender_id'))), 'number') is not null, true, 'the sale is finalized on the capture');
select is((select amount_minor || '/' || authorized_minor from public.counter_tenders where id = pg_temp.f(current_setting('t.t1'), 'tender_id')::uuid) || ' ' || (select frozen #>> '{totals,gross_minor}' from public.counter_receipts where id = current_setting('t.c')::uuid),
  '1200/1500 1200', '12.00 captured counts, 3.00 is released, the gross is 12.00');
select set_config('t.d', pg_temp.newdraft(1131, 'f-4'), false);
select set_config('t.t2', pg_temp.treq(1, 1132, current_setting('t.d')::uuid, 1200), false);
select is(pg_temp.tauth(1133, pg_temp.f(current_setting('t.t2'), 'tender_id')::uuid, 'refused', 1200), 'ERR DKL06 authorized', 'a refused answer authorises nothing');

-- the table holds the rules on a direct write; the offline sale's tender carries its cash given
select throws_ok(format($q$update public.counter_tenders set cash_given_minor = 1200, change_minor = 0 where id = %L$q$, pg_temp.f(current_setting('t.t2'), 'tender_id')), 'DKL03', null, 'a tender is never given cash facts afterwards: what it was is kept');
select ok(position('''cash_given_minor'', v_given' in pg_get_functiondef('public.counter_offline_sync_v1(uuid, uuid, timestamptz, jsonb)'::regprocedure)) > 0, 'an offline sale''s cash tender carries the cash given it was made with');

select * from finish();
rollback;
