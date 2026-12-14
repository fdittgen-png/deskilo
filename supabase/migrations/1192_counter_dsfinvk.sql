-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one constraint widened on counter_tse_transactions; counter_tse_transfer_begin_v1 restated; counter_invoice_payment_v1
-- and counter_invoice_payment_reverse_v1 patched at their anchors; Germany's settle_invoice rows open; one table and
-- three functions new for the DSFinV-K export and the registration sheet)
--
-- #5016 -- Germany: a till payment of an invoice is signed by the TSE.
--   * Under the register obligation, a payment at the till that settles an invoice is its own TSE transaction, made
--     before the payment is written: a receipt (DSFinV-K Forderungsauflösung, process type Kassenbeleg) with the amount
--     per payment type (CASH, NON_CASH) and the whole amount under the VAT rate NULL. There is no VAT split: the VAT
--     was on the invoice. It is asked the way a refund or a drawer entry is (1071): the payment is refused as unsigned
--     (DKL01 `tse_unsigned`, with what to sign and where), the till asks `counter-tse-de` once with the transfer kind
--     `invoice_payment`, and sends the payment once more. Signed, or failed with the outage recorded (AEAO zu § 146a
--     Nr. 1.14), the payment is written and its frozen receipt carries the TSE block, as a sale's does.
--   * Germany's settle_invoice rows open as its issue_receipt rows are: the TSE adapter under the register obligation,
--     the receipt adapter without it (#4970's decision of 13 Dec 2026).
--   * The reversal of such a payment is not yet signed: under the register obligation it is refused (DKL01 `tse`)
--     before anything is numbered, as France refused a journalled payment before it was journalled.
--
-- #4370, #4934 -- Germany: the till data leaves in the tax authority's export format (DSFinV-K), and the registration
-- data of § 146a(4) AO is ready.
--   * `counter_dsfinvk_period_v1` reads one period of one business as the export writes it: the master data (the
--     business, its tills, the TSEs by serial), the receipts with their lines, tenders and TSE blocks, the cash moved
--     in and out and the refunds with their transactions, and the day closes. A period in which a till session is still
--     open is refused (DKL14 `sessions_open`: close every till first). The export right is `exportData`, under the
--     flag `counterTseDe`. The file itself is written by the app, one writer per DSFinV-K version, chosen by each
--     record's recording date; the same period gives the same bytes.
--   * `counter_dsfinvk_record_v1` records each export (who, when, the period, the versions written, sha256, bytes,
--     files) in `counter_fiscal_exports`, as `book_exports` does; a repeat of the same bytes says so.
--   * `counter_tse_registration_v1` lists what the business reports for each till and each TSE (type, serial, start and
--     end of use) from the stored facts: the tills, and the TSEs and clients as their signed transactions name them.

-- ── 1. a transfer may be a payment of an invoice ─────────────────────────────────────────────────────────────────────
alter table public.counter_tse_transactions
  drop constraint counter_tse_transactions_transfer_kind,
  add constraint counter_tse_transactions_transfer_kind
    check (transfer_kind is null or transfer_kind in ('refund', 'paid_in', 'paid_out', 'invoice_payment'));

-- ── 2. the transfer's transaction, asked by the cashier's own session ──────────────────────────────────────────────────
-- [p_call]: {kind: refund, correction_id, refunds}, {kind: paid_in | paid_out, session_id, amount_minor, reason,
-- purchase_document_id} or {kind: invoice_payment, session_id, invoice_id, amount_minor, tenders}. What is signed is what
-- the command would record: it is run and its refusal read.
-- restates 1071
create or replace function public.counter_tse_transfer_begin_v1(p_workspace_id uuid, p_request_id uuid, p_call jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_conn public.counter_tse_connections;
  v_tx public.counter_tse_transactions;
  v_kind text := p_call ->> 'kind';
  v_detail jsonb;
  v_text text;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or coalesce(v_kind, '') not in ('refund', 'paid_in', 'paid_out', 'invoice_payment') then
    perform public.refuse('DKL02', '{"reason": "tse_transfer"}'::jsonb, 'a transfer is signed with its request and its kind');
  end if;
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id;
  if v_tx.id is null then
    begin
      if v_kind = 'refund' then
        perform public.counter_refund_v1(p_workspace_id, p_request_id, (p_call ->> 'correction_id')::uuid, p_call -> 'refunds');
      elsif v_kind = 'invoice_payment' then
        perform public.counter_invoice_payment_v1(p_workspace_id, p_request_id, nullif(p_call ->> 'session_id', '')::uuid,
          (p_call ->> 'invoice_id')::uuid, (p_call ->> 'amount_minor')::bigint, p_call -> 'tenders');
      else
        perform public.counter_cash_entry_v1(p_workspace_id, p_request_id, (p_call ->> 'session_id')::uuid, v_kind,
          (p_call ->> 'amount_minor')::bigint, p_call ->> 'reason', nullif(p_call ->> 'purchase_document_id', '')::uuid);
      end if;
      -- the command went through: no TSE is asked here; this refusal undoes it
      perform public.refuse('DKL02', '{"reason": "tse_not_required"}'::jsonb, 'this movement is not signed by a TSE');
    exception when sqlstate 'DKL01' then
      get stacked diagnostics v_text = pg_exception_detail;
      v_detail := case when v_text like '{%' then v_text::jsonb end;
      if v_detail is null or v_detail ->> 'reason' <> 'tse_unsigned' then
        raise;
      end if;
    end;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data,
                                                 transfer_request_id, transfer_kind)
    values (p_workspace_id, null, 1, (v_detail ->> 'till_id')::uuid, v_detail -> 'signed_data', p_request_id, v_kind)
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', null, 'kind', v_tx.transfer_kind, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data)),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$fn$;
revoke execute on function public.counter_tse_transfer_begin_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.counter_tse_transfer_begin_v1(uuid, uuid, jsonb) to authenticated;

-- ── 3. the payment of an invoice is signed first, and its receipt carries what the TSE signed ─────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
declare
  v_pattern text;
  v_out text;
begin
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $a$  v_left bigint;
begin$a$,
    $a$v_left bigint;
  v_tse public.counter_tse_transactions;
begin$a$);
  if v_new is null then
    raise exception 'counter_invoice_payment_v1 declare anchor not found' using errcode = 'P0001';
  end if;
  v_def := v_new;
  v_new := pg_temp.anchor_replace(v_def,
    $a$  -- everything is accepted: now the number, the credit and its part of the invoice$a$,
    $a$-- #5016 -- under Germany's register obligation the payment is signed by the TSE first: a receipt settling a
  -- receivable (Forderungsauflösung), the amount per payment type, the whole amount under the VAT rate NULL
  if public.counter_tse_required(p_workspace_id) then
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_sess.till_id,
      public.counter_tse_transfer_data(
        (select jsonb_object_agg(g.kind, g.total) from (
           select case when t ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end kind, sum((t ->> 'amount_minor')::bigint)::bigint total
             from jsonb_array_elements(p_tenders) t group by 1) g), v_currency) || '{"receipt_type": "RECEIPT"}'::jsonb);
  end if;

  -- everything is accepted: now the number, the credit and its part of the invoice$a$);
  if v_new is null then
    raise exception 'counter_invoice_payment_v1 sign anchor not found' using errcode = 'P0001';
  end if;
  v_def := v_new;
  v_new := pg_temp.anchor_replace(v_def,
    $a$    'corrects', null);$a$,
    $a$'corrects', null);
  if v_tse.id is not null then
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tse));
  end if;$a$);
  if v_new is null then
    raise exception 'counter_invoice_payment_v1 frozen anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;

  v_def := pg_get_functiondef('public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $a$      'a journalled till reverses no payment of an invoice yet');
  end if;$a$,
    $a$'a journalled till reverses no payment of an invoice yet');
  end if;
  -- #5016 -- the TSE signs the payment; its reversal is not signed yet, so none is made under the register obligation
  if public.counter_tse_required(p_workspace_id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse', 'operation', 'settle_invoice'),
      'a German till reverses no payment of an invoice yet');
  end if;$a$);
  if v_new is null then
    raise exception 'counter_invoice_payment_reverse_v1 anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- Germany states settle_invoice as it states issue_receipt in each case: the TSE adapter under the register obligation,
-- the receipt adapter without it
update public.counter_country_operations s
   set adapter = i.adapter, outcome = i.outcome, reason = i.reason, confirmed = false,
       evidence = case when i.outcome <> 'supported' then i.evidence
                       when s.regime = 'register_required'
                       then 'pgTAP 782 (a German till payment of an invoice is signed by the TSE as a settled receivable, no VAT split; never unsigned)'
                       else 'pgTAP 761 (a payment at the till settles an invoice and adds no revenue)' end
  from public.counter_country_operations i
 where s.country_code = 'DE' and s.operation = 'settle_invoice'
   and i.country_code = 'DE' and i.operation = 'issue_receipt' and i.regime = s.regime;

-- ── 4. the DSFinV-K exports, recorded ────────────────────────────────────────────────────────────────────────────────
create table public.counter_fiscal_exports (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  format_id text not null check (format_id in ('dsfinvk')),
  versions text[] not null check (cardinality(versions) between 1 and 4),
  period_from date not null,
  period_to date not null,
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  byte_count bigint not null check (byte_count >= 0),
  file_count int not null check (file_count >= 0),
  provider_export boolean not null default false,
  exported_by_member_id uuid not null,
  exported_at timestamptz not null default clock_timestamp(),
  check (period_to >= period_from),
  foreign key (workspace_id, exported_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('counter_fiscal_exports');
select public.ensure_table_guards('public.counter_fiscal_exports', array['exportData', 'viewFinances']);
create index counter_fiscal_exports_workspace on public.counter_fiscal_exports (workspace_id, exported_at desc);
comment on table public.counter_fiscal_exports is
  'Each export of the till data in the tax authority''s format (DSFinV-K, #4370): the period, the versions written, the fingerprint of the file, who and when. Written by counter_dsfinvk_record_v1 only.';
comment on column public.counter_fiscal_exports.versions is 'audience: all row readers -- the DSFinV-K versions the file holds, one per recording-date range (#4934)';
comment on column public.counter_fiscal_exports.provider_export is 'audience: all row readers -- the TSE provider''s export was attached as supplied';

-- The exporter of [p_workspace_id]: an active member with the export right, the German TSE flag on.
create or replace function public.counter_dsfinvk_exporter(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'not allowed to export the till data' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'counterTseDe') then
    perform public.refuse('DKL01', '{"reason": "adapter_off", "operation": "export_fiscal"}'::jsonb,
      'the German TSE is not turned on for this business');
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.counter_dsfinvk_exporter(uuid) from public, anon, authenticated;

-- The transactions a transfer signed, as the export lists them.
create or replace function public.counter_dsfinvk_transfer_tse(p_workspace_id uuid, p_request_id uuid)
returns jsonb language sql stable set search_path = public as $fn$
  select public.counter_tse_block(t) from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id and t.state in ('signed', 'failed')
$fn$;
revoke execute on function public.counter_dsfinvk_transfer_tse(uuid, uuid) from public, anon, authenticated;

-- One period [p_from, p_to] (the business's days) as the export writes it.
create or replace function public.counter_dsfinvk_period_v1(p_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_tz text;
  v_from timestamptz;
  v_to timestamptz;
begin
  perform public.counter_dsfinvk_exporter(p_workspace_id);
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 366 then
    perform public.refuse('DKL02', '{"reason": "export_period"}'::jsonb, 'an export covers one to 367 days');
  end if;
  select coalesce(w.timezone, 'Europe/Berlin') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_from := p_from::timestamp at time zone v_tz;
  v_to := (p_to + 1)::timestamp at time zone v_tz;
  if exists (select 1 from public.counter_till_sessions s
              where s.workspace_id = p_workspace_id and s.state = 'open' and s.opened_at < v_to) then
    perform public.refuse('DKL14', '{"reason": "sessions_open"}'::jsonb, 'close every till first');
  end if;
  return jsonb_build_object(
    'period', jsonb_build_object('from', p_from, 'to', p_to, 'time_zone', v_tz),
    'business', (select jsonb_build_object('name', w.name, 'country', w.country_code, 'currency', w.currency_code,
        'street', coalesce(public.setting_value(p_workspace_id, 'workspace.street') #>> '{}', ''),
        'postal_code', coalesce(public.setting_value(p_workspace_id, 'workspace.postal_code') #>> '{}', ''),
        'city', coalesce(public.setting_value(p_workspace_id, 'workspace.city') #>> '{}', ''),
        'vat_id', coalesce(public.setting_value(p_workspace_id, 'workspace.vat_id') #>> '{}', ''))
      from public.workspaces w where w.id = p_workspace_id),
    'tills', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'active', t.active,
        'created_at', t.created_datetime) order by t.created_datetime, t.id)
      from public.counter_tills t where t.workspace_id = p_workspace_id and t.created_datetime < v_to), '[]'::jsonb),
    'receipts', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'number', r.number,
        'finalized_at', r.finalized_at, 'till_id', s.till_id, 'currency', r.currency, 'total_minor', r.total_minor,
        'tax_minor', r.tax_minor, 'corrects', o.number, 'frozen', r.frozen,
        'tenders', coalesce((select jsonb_agg(jsonb_build_object('kind', t.kind, 'amount_minor', t.amount_minor) order by t.part)
                               from public.counter_tenders t where t.receipt_id = r.id and t.state = 'accepted'), '[]'::jsonb))
        order by r.finalized_at, r.number)
      from public.counter_receipts r
      left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
      left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
      where r.workspace_id = p_workspace_id and r.state = 'finalized' and r.finalized_at >= v_from and r.finalized_at < v_to), '[]'::jsonb),
    'cash_entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'amount_minor', e.amount_minor,
        'reason', e.reason, 'at', e.created_datetime, 'till_id', s.till_id,
        'tse', public.counter_dsfinvk_transfer_tse(p_workspace_id, e.request_id)) order by e.created_datetime, e.id)
      from public.counter_cash_entries e
      join public.counter_till_sessions s on s.workspace_id = e.workspace_id and s.id = e.session_id
      where e.workspace_id = p_workspace_id and e.created_datetime >= v_from and e.created_datetime < v_to), '[]'::jsonb),
    'refunds', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'receipt', r.number, 'kind', f.kind,
        'amount_minor', f.amount_minor, 'at', f.created_datetime,
        'till_id', (select s.till_id from public.counter_till_sessions s where s.workspace_id = f.workspace_id and s.id = f.till_session_id),
        'tse', public.counter_dsfinvk_transfer_tse(p_workspace_id, f.request_id)) order by f.created_datetime, f.id)
      from public.counter_refunds f join public.counter_receipts r on r.id = f.receipt_id
      where f.workspace_id = p_workspace_id and f.created_datetime >= v_from and f.created_datetime < v_to), '[]'::jsonb),
    'day_closes', coalesce((select jsonb_agg(jsonb_build_object('number', d.number, 'business_date', d.business_date,
        'site_key', d.site_key, 'closed_at', d.created_datetime, 'report', d.report) order by d.business_date, d.number)
      from public.counter_day_closes d
      where d.workspace_id = p_workspace_id and d.business_date between p_from and p_to), '[]'::jsonb),
    'tse', public.counter_tse_units(p_workspace_id, v_to));
end;
$fn$;
revoke execute on function public.counter_dsfinvk_period_v1(uuid, date, date) from public, anon;
grant execute on function public.counter_dsfinvk_period_v1(uuid, date, date) to authenticated;

-- The TSEs and their clients as the signed transactions name them, up to [p_before]: each serial with its first and
-- last signature; a serial whose successor began signing ended then.
create or replace function public.counter_tse_units(p_workspace_id uuid, p_before timestamptz)
returns jsonb language sql stable set search_path = public as $fn$
  with signed as (
    select t.tss_serial_number serial, t.client_serial_number client, t.till_id, t.signature_algorithm algorithm,
           t.public_key, coalesce(t.time_start, t.time_end) at_start, coalesce(t.time_end, t.time_start) at_end
      from public.counter_tse_transactions t
     where t.workspace_id = p_workspace_id and t.state = 'signed' and t.tss_serial_number is not null
       and coalesce(t.time_end, t.time_start) < p_before),
  units as (
    select serial, min(algorithm) algorithm, min(public_key) public_key, min(at_start) first_use, max(at_end) last_use
      from signed group by serial),
  clients as (
    select serial, client, till_id, min(at_start) first_use, max(at_end) last_use from signed group by serial, client, till_id)
  select jsonb_build_object(
    'units', coalesce((select jsonb_agg(jsonb_build_object('serial', u.serial, 'algorithm', u.algorithm, 'public_key', u.public_key,
        'first_use', u.first_use, 'last_use', u.last_use,
        'replaced_at', (select min(n.first_use) from units n where n.first_use > u.last_use)) order by u.first_use, u.serial)
      from units u), '[]'::jsonb),
    'clients', coalesce((select jsonb_agg(jsonb_build_object('serial', c.serial, 'client', c.client, 'till_id', c.till_id,
        'first_use', c.first_use, 'last_use', c.last_use) order by c.first_use, c.client)
      from clients c), '[]'::jsonb),
    'provider', (select jsonb_build_object('provider', c.provider, 'environment', c.environment, 'connected_at', c.created_datetime)
      from public.counter_tse_connections c where c.workspace_id = p_workspace_id))
$fn$;
revoke execute on function public.counter_tse_units(uuid, timestamptz) from public, anon, authenticated;

-- The export of a period, recorded once it is written: what the app wrote, by whom.
create or replace function public.counter_dsfinvk_record_v1(p_workspace_id uuid, p_from date, p_to date, p_versions text[],
                                                            p_sha256 text, p_bytes bigint, p_files int, p_provider_export boolean)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_row public.counter_fiscal_exports;
  v_repeated boolean;
begin
  v_me := public.counter_dsfinvk_exporter(p_workspace_id);
  if p_from is null or p_to is null or p_to < p_from or coalesce(p_sha256, '') !~ '^[0-9a-f]{64}$'
     or coalesce(p_bytes, -1) < 0 or coalesce(p_files, -1) < 0 or coalesce(cardinality(p_versions), 0) = 0
     or exists (select 1 from unnest(p_versions) v where v not in ('2.4', '3.0')) then
    perform public.refuse('DKL02', '{"reason": "export_record"}'::jsonb, 'an export is recorded with its period, versions and fingerprint');
  end if;
  select exists (select 1 from public.counter_fiscal_exports x where x.workspace_id = p_workspace_id and x.period_from = p_from
                   and x.period_to = p_to and x.sha256 = p_sha256) into v_repeated;
  insert into public.counter_fiscal_exports (workspace_id, format_id, versions, period_from, period_to, sha256, byte_count,
                                             file_count, provider_export, exported_by_member_id)
  values (p_workspace_id, 'dsfinvk', p_versions, p_from, p_to, p_sha256, p_bytes, p_files, coalesce(p_provider_export, false), v_me)
  returning * into v_row;
  return jsonb_build_object('export_id', v_row.id, 'exported_at', v_row.exported_at, 'repeated', v_repeated);
end;
$fn$;
revoke execute on function public.counter_dsfinvk_record_v1(uuid, date, date, text[], text, bigint, int, boolean) from public, anon;
grant execute on function public.counter_dsfinvk_record_v1(uuid, date, date, text[], text, bigint, int, boolean) to authenticated;

-- ── 5. the registration sheet (§ 146a(4) AO) ────────────────────────────────────────────────────────────────────────
-- What the business reports per till and per TSE, from the stored facts; the operator submits it.
create or replace function public.counter_tse_registration_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.counter_dsfinvk_exporter(p_workspace_id);
  return jsonb_build_object(
    'business', (select jsonb_build_object('name', w.name,
        'street', coalesce(public.setting_value(p_workspace_id, 'workspace.street') #>> '{}', ''),
        'postal_code', coalesce(public.setting_value(p_workspace_id, 'workspace.postal_code') #>> '{}', ''),
        'city', coalesce(public.setting_value(p_workspace_id, 'workspace.city') #>> '{}', ''),
        'vat_id', coalesce(public.setting_value(p_workspace_id, 'workspace.vat_id') #>> '{}', ''))
      from public.workspaces w where w.id = p_workspace_id),
    'tills', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'active', t.active,
        'created_at', t.created_datetime, 'ended_at', case when not t.active then t.modified_datetime end)
        order by t.created_datetime, t.id)
      from public.counter_tills t where t.workspace_id = p_workspace_id), '[]'::jsonb),
    'tse', public.counter_tse_units(p_workspace_id, 'infinity'::timestamptz),
    'certifications', coalesce((select jsonb_agg(jsonb_build_object('reference', e.reference, 'binding', e.binding,
        'recorded_at', e.recorded_at) order by e.recorded_at)
      from public.counter_evidence e where e.workspace_id = p_workspace_id and e.kind = 'tse_certification'), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.counter_tse_registration_v1(uuid) from public, anon;
grant execute on function public.counter_tse_registration_v1(uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1192);
