-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4370, #4934 (1192): the till data of a German business leaves in the tax authority's format. One period is read as
-- the export writes it -- the master data, the receipts, the cash moved with its TSE transaction, the day closes, the
-- TSEs by serial (a replaced TSE ends when its successor begins) -- with the export right only, the German TSE flag on,
-- and every till of the period closed ("close every till first"); another business's data is absent. Each export is
-- recorded (who, the period, the versions, the fingerprint), and a repeat of the same bytes says so. The registration
-- sheet lists the tills and the TSEs from the stored facts. Rolled back.
begin;
select plan(15);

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
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), ' ' || sqlerrm);
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.period(p_user int, p_ws int, p_from text, p_to text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_dsfinvk_period_v1(%L, %L, %L)::text', pg_temp.u(p_ws), p_from, p_to))
$f$;
create or replace function pg_temp.rec(p_versions text, p_sha text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_dsfinvk_record_v1(%L, %L, %L, %L::text[], %L, 4096, 23, true)::text',
    pg_temp.u(101), '2026-12-01', '2026-12-07', p_versions, p_sha))
$f$;
-- a transfer the TSE signed, as the edge function leaves it
create or replace function pg_temp.tx(p_ws int, p_req int, p_till text, p_serial text, p_n int, p_at timestamptz) returns void language sql as $f$
  insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data, transfer_request_id,
    transfer_kind, state, tx_number, time_start, time_end, signature_value, signature_algorithm, signature_counter, public_key,
    tss_serial_number, client_serial_number, qr_code_data)
  values (pg_temp.u(p_ws), null, 1, p_till::uuid, '{}'::jsonb, pg_temp.u(p_req), 'paid_in', 'signed', p_n, p_at, p_at + interval '2 seconds',
    'c2ln' || p_n, 'ecdsa-plain-SHA256', 100 + p_n, 'cHVi', p_serial, 'client-1', 'V0;client-1;' || p_n)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cdsf-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Bäckerei Export', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterTseDe": true}', '{}'),
  (pg_temp.u(102), 'Andere Bäckerei', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(3), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterTseDe": true}', '{}'),
  (pg_temp.u(103), 'Ohne TSE', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(4), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active'),
  (pg_temp.u(204), pg_temp.u(103), pg_temp.u(4), true, true, 'active');
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u(w), 'counter.fiscal_obligation', '"register_required"'::jsonb from unnest(array[101, 102, 103]) w;
do $d$ begin
  perform set_config('t.till', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(101), pg_temp.u(7001), 'Kasse 1')), 'till_id'), false);
  perform set_config('t.s', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 10000, null)::text',
    pg_temp.u(101), pg_temp.u(7002), current_setting('t.till'))), 'session_id'), false);
  perform set_config('t.till2', pg_temp.f(pg_temp.run_as(pg_temp.u(3), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text',
    pg_temp.u(102), pg_temp.u(7101), 'Kasse A')), 'till_id'), false);
  perform set_config('t.s2', pg_temp.f(pg_temp.run_as(pg_temp.u(3), format('select public.counter_session_open_v1(%L, %L, %L, 5000, null)::text',
    pg_temp.u(102), pg_temp.u(7102), current_setting('t.till2'))), 'session_id'), false);
  -- the first TSE signs until it is replaced; the second signs a paid-in of this period
  perform pg_temp.tx(101, 8001, current_setting('t.till'), 'tss-old', 1, now() - interval '20 days');
  perform pg_temp.tx(101, 8002, current_setting('t.till'), 'tss-new', 2, now() - interval '1 hour');
  perform pg_temp.tx(102, 8101, current_setting('t.till2'), 'tss-other', 1, now() - interval '1 hour');
end $d$;
insert into public.counter_cash_entries (workspace_id, session_id, kind, amount_minor, reason, recorded_by_member_id, request_id) values
  (pg_temp.u(101), current_setting('t.s')::uuid, 'paid_in', 2000, 'change', pg_temp.u(201), pg_temp.u(8002)),
  (pg_temp.u(102), current_setting('t.s2')::uuid, 'paid_in', 700, 'change', pg_temp.u(203), pg_temp.u(8101));
select set_config('t.from', (public.workspace_today(pg_temp.u(101)) - 3)::text, false);
select set_config('t.to', public.workspace_today(pg_temp.u(101))::text, false);

-- ── who may export, and when ──
select is(left(pg_temp.period(2, 101, current_setting('t.from'), current_setting('t.to')), 9), 'ERR DKN01',
  'a member without the export right is refused');
select is(left(pg_temp.period(4, 103, current_setting('t.from'), current_setting('t.to')), 9), 'ERR DKL01',
  'without the German TSE turned on there is nothing to export');
select is(pg_temp.period(1, 101, current_setting('t.from'), current_setting('t.to')), 'ERR DKL14 {"reason": "sessions_open"}',
  'a period with a till session still open is refused: close every till first');
select is(left(pg_temp.period(1, 101, current_setting('t.to'), current_setting('t.from')), 9), 'ERR DKL02',
  'a period that ends before it starts is refused');
do $d$ begin
  -- counted as expected (the float and the cash paid in), so no reason is asked
  perform set_config('t.c', pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_close_v1(%L, %L, %L, %s, null::jsonb, null, 0)::text',
    pg_temp.u(101), pg_temp.u(7003), current_setting('t.s'),
    (public.counter_session_cash(current_setting('t.s')::uuid) ->> 'expected_minor'))), false);
end $d$;
select is(case when current_setting('t.c') like '{%' then '{' else current_setting('t.c') end, '{', 'the till session closes, counted as expected');

-- ── the period as the export writes it ──
select set_config('t.p', pg_temp.period(1, 101, current_setting('t.from'), current_setting('t.to')), false);
select is(case when current_setting('t.p') like '{%' then '{' else left(current_setting('t.p'), 300) end, '{', 'with every till closed, the period is read');
select is((current_setting('t.p')::jsonb #>> '{business,name}') || ' ' || (current_setting('t.p')::jsonb #>> '{period,time_zone}')
          || ' ' || jsonb_array_length(current_setting('t.p')::jsonb -> 'tills'),
  'Bäckerei Export Europe/Berlin 1', 'the master data: the business, its time zone, its tills');
select is((select string_agg((e ->> 'amount_minor') || ':' || (e #>> '{tse,number}') || ':' || (e #>> '{tse,tss_serial_number}'), ',')
             from jsonb_array_elements(current_setting('t.p')::jsonb -> 'cash_entries') e),
  '2000:2:tss-new', 'the cash paid in, with the TSE transaction that signed it; another business''s entry is absent');
select is(position(pg_temp.u(102)::text in current_setting('t.p')) || ' ' || position('tss-other' in current_setting('t.p')), '0 0',
  'nothing of another business is in the period');
select is((select string_agg((u ->> 'serial') || ':' || ((u ->> 'replaced_at') is not null)::text, ',')
             from jsonb_array_elements(current_setting('t.p')::jsonb #> '{tse,units}') u),
  'tss-old:true,tss-new:false', 'each TSE by its serial, in the order it began; the replaced one ends when its successor begins');

-- ── every export is recorded; the same bytes again say so ──
select is(pg_temp.f(pg_temp.rec('{2.4}', repeat('a', 64)), 'repeated') || ' ' || pg_temp.f(pg_temp.rec('{2.4}', repeat('a', 64)), 'repeated'),
  'false true', 'an export is recorded with its fingerprint; the same period with the same bytes is a repeat');
select is(left(pg_temp.rec('{9.9}', repeat('b', 64)), 9), 'ERR DKL02', 'a DSFinV-K version no writer knows is refused');
select is((select count(*)::text || ' ' || min(array_to_string(versions, ',')) || ' ' || bool_and(provider_export)::text
             from public.counter_fiscal_exports where workspace_id = pg_temp.u(101) and exported_by_member_id = pg_temp.u(201)),
  '2 2.4 true', 'who exported, the versions written, and whether the provider''s TSE export was attached');
select is(pg_temp.run_as(pg_temp.u(2), format('select count(*)::text from public.counter_fiscal_exports where workspace_id = %L', pg_temp.u(101))),
  '0', 'a member without the right reads no export record');

-- ── the registration sheet (§ 146a(4) AO) ──
select is((select (r #>> '{tills,0,name}') || ' ' || jsonb_array_length(r #> '{tse,units}') || ' ' || (r #>> '{tse,units,0,serial}')
             from (select pg_temp.run_as(pg_temp.u(1), format('select public.counter_tse_registration_v1(%L)::text', pg_temp.u(101)))::jsonb r) x),
  'Kasse 1 2 tss-old', 'the registration lists each till and each TSE from the stored facts');

select * from finish();
rollback;
