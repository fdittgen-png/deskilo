-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; book_exports.profile_id; record_book_export_v1 gains one defaulted parameter; export_workspace_records restated)
--
-- #4532 (FIN-08, #4500 package 4) -- an export starts from a profile that keeps what is typed on every run.
--   * accounting_export_profiles(workspace_id, site_id, target, format_id, settings, retired_at): per issuer site (null = the business
--     as a whole), target and format, the format's own settings. The DATEV settings are the consultant number (1 to 7 digits), the client
--     number (1 to 5 digits), the account length (4 to 8), the first debtor and the first creditor account, the cost centre of a row whose
--     document names no site, and whether the voucher PDFs travel with the file. One active profile per issuer site, target and format.
--     Never deleted, only retired.
--   * accounting_export_profile_save_v1 (a new profile, a change of its settings) and accounting_export_profile_retire_v1 (retire and bring
--     back) are the commands, for the right workspaceSettings and the feature accountingExportProfiles (a child of accountingConnectors).
--     A profile is read by whoever holds exportData or workspaceSettings.
--   * book_exports.profile_id names the profile an export started from; record_book_export_v1 takes it (a profile of the business, active or
--     retired since, else DKX05) beside what it already logged.
--   * The table joins the business's export.
-- A refusal carries DKX05 (checked free in lib/core/codes/dk_code.dart; its words are the app's).

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('accountingExportProfiles', 'accountingConnectors', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

create table public.accounting_export_profiles (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  issuer_site_id uuid references public.sites (id),
  target text not null check (target ~ '^[a-z][a-z0-9_]{0,59}$'),
  format_id text not null check (char_length(format_id) between 1 and 60),
  settings jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  retired_at timestamptz
);
select public.ensure_system_columns('accounting_export_profiles');
create unique index accounting_export_profiles_active on public.accounting_export_profiles
  (workspace_id, coalesce(issuer_site_id, '00000000-0000-0000-0000-000000000000'::uuid), target, format_id)
  where retired_at is null;
select public.ensure_table_guards('public.accounting_export_profiles', array['exportData', 'workspaceSettings']);

-- the rules of a row: never deleted (but with its business), its business, issuer, target and format never move
create or replace function public.accounting_export_profiles_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'an export profile is retired, never deleted' using errcode = 'DKX05', detail = 'profile_fixed';
  end if;
  if new.workspace_id <> old.workspace_id or new.issuer_site_id is distinct from old.issuer_site_id
     or new.target <> old.target or new.format_id <> old.format_id then
    raise exception 'the issuer, target and format of an export profile never change' using errcode = 'DKX05', detail = 'profile_fixed';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.accounting_export_profiles_guard() from public, anon, authenticated;
create trigger accounting_export_profiles_rules before update or delete on public.accounting_export_profiles
  for each row execute function public.accounting_export_profiles_guard();

-- the settings of a format, or the refusal that names what is wrong
create or replace function public.accounting_export_settings_check(p_format_id text, p_settings jsonb)
returns void language plpgsql immutable set search_path = public as $fn$
declare
  v_key text;
  v_allowed text[];
begin
  if p_format_id <> 'datev' then
    if p_settings <> '{}'::jsonb then
      raise exception 'this format keeps no settings' using errcode = 'DKX05', detail = 'settings_unknown';
    end if;
    return;
  end if;
  v_allowed := array['consultant_number', 'client_number', 'account_length', 'debtor_base', 'creditor_base', 'cost_centre', 'voucher_links'];
  for v_key in select jsonb_object_keys(p_settings) loop
    if not (v_key = any (v_allowed)) then
      raise exception 'a DATEV profile has no setting called %', v_key using errcode = 'DKX05', detail = 'settings_unknown';
    end if;
  end loop;
  if p_settings ? 'consultant_number' and (jsonb_typeof(p_settings -> 'consultant_number') <> 'string'
     or (p_settings ->> 'consultant_number') !~ '^[0-9]{1,7}$') then
    raise exception 'the consultant number is 1 to 7 digits' using errcode = 'DKX05', detail = 'consultant_number';
  end if;
  if p_settings ? 'client_number' and (jsonb_typeof(p_settings -> 'client_number') <> 'string'
     or (p_settings ->> 'client_number') !~ '^[0-9]{1,5}$') then
    raise exception 'the client number is 1 to 5 digits' using errcode = 'DKX05', detail = 'client_number';
  end if;
  if p_settings ? 'account_length' and (jsonb_typeof(p_settings -> 'account_length') <> 'number'
     or (p_settings ->> 'account_length') !~ '^[4-8]$') then
    raise exception 'the account length is 4 to 8' using errcode = 'DKX05', detail = 'account_length';
  end if;
  if p_settings ? 'debtor_base' and (jsonb_typeof(p_settings -> 'debtor_base') <> 'number'
     or (p_settings ->> 'debtor_base') !~ '^[0-9]{1,9}$') then
    raise exception 'the first debtor account is a number' using errcode = 'DKX05', detail = 'debtor_base';
  end if;
  if p_settings ? 'creditor_base' and (jsonb_typeof(p_settings -> 'creditor_base') <> 'number'
     or (p_settings ->> 'creditor_base') !~ '^[0-9]{1,9}$') then
    raise exception 'the first creditor account is a number' using errcode = 'DKX05', detail = 'creditor_base';
  end if;
  if p_settings ? 'cost_centre' and (jsonb_typeof(p_settings -> 'cost_centre') <> 'string'
     or char_length(p_settings ->> 'cost_centre') > 40) then
    raise exception 'the cost centre is at most 40 characters' using errcode = 'DKX05', detail = 'cost_centre';
  end if;
  if p_settings ? 'voucher_links' and jsonb_typeof(p_settings -> 'voucher_links') <> 'boolean' then
    raise exception 'voucher links are on or off' using errcode = 'DKX05', detail = 'voucher_links';
  end if;
end;
$fn$;
revoke execute on function public.accounting_export_settings_check(text, jsonb) from public, anon, authenticated;

-- ── writing: one command creates or edits, one retires or brings back ────────────────────────────────────
create or replace function public.accounting_export_profile_save_v1(p_workspace_id uuid, p_request_id uuid, p_profile jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.accounting_export_profiles;
  v_site uuid;
  v_target text;
  v_format text;
  v_settings jsonb;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'accountingExportProfiles', 'not allowed to maintain the accounting export profiles', 'the accounting export profiles are off');
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'an export profile is an object' using errcode = 'DKX05', detail = 'profile_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_profile::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'accounting_export_profile_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if nullif(p_profile ->> 'id', '') is not null then
    select * into v_row from public.accounting_export_profiles
     where id = (p_profile ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'accounting_export_profile_unknown' using errcode = 'DKX05', detail = 'accounting_export_profile_unknown';
    end if;
  end if;
  v_settings := coalesce(p_profile -> 'settings', v_row.settings, '{}'::jsonb);
  if v_row.id is null then
    v_site := nullif(p_profile ->> 'issuer_site_id', '')::uuid;
    v_target := btrim(coalesce(p_profile ->> 'target', ''));
    v_format := btrim(coalesce(p_profile ->> 'format_id', ''));
    if v_target !~ '^[a-z][a-z0-9_]{0,59}$' or v_format = '' or char_length(v_format) > 60 then
      raise exception 'an export profile names a target and a format' using errcode = 'DKX05', detail = 'profile_malformed';
    end if;
    if v_site is not null and not exists (select 1 from public.sites s where s.id = v_site and s.workspace_id = p_workspace_id) then
      raise exception 'the issuer site is not a site of the business' using errcode = 'DKX05', detail = 'site_unknown';
    end if;
  else
    v_format := v_row.format_id;
  end if;
  perform public.accounting_export_settings_check(v_format, v_settings);
  if v_row.id is null then
    if exists (select 1 from public.accounting_export_profiles x
                where x.workspace_id = p_workspace_id and x.retired_at is null and x.issuer_site_id is not distinct from v_site
                  and x.target = v_target and x.format_id = v_format) then
      raise exception 'this issuer already has a profile for this format' using errcode = 'DKX05', detail = 'profile_taken';
    end if;
    insert into public.accounting_export_profiles (workspace_id, issuer_site_id, target, format_id, settings)
    values (p_workspace_id, v_site, v_target, v_format, v_settings) returning * into v_row;
  else
    update public.accounting_export_profiles set settings = v_settings where id = v_row.id returning * into v_row;
  end if;
  v_out := jsonb_build_object('id', v_row.id, 'issuer_site_id', v_row.issuer_site_id, 'target', v_row.target, 'format_id', v_row.format_id,
                              'settings', v_row.settings, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'accounting_export_profile_save', v_digest, v_out);
end;
$fn$;
revoke execute on function public.accounting_export_profile_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.accounting_export_profile_save_v1(uuid, uuid, jsonb) to authenticated;

create or replace function public.accounting_export_profile_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.accounting_export_profiles;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'accountingExportProfiles', 'not allowed to maintain the accounting export profiles', 'the accounting export profiles are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'accounting_export_profile_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.accounting_export_profiles where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'accounting_export_profile_unknown' using errcode = 'DKX05', detail = 'accounting_export_profile_unknown';
  end if;
  -- bringing one back must not meet another active profile of the same issuer, target and format
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.accounting_export_profiles x
        where x.workspace_id = p_workspace_id and x.retired_at is null and x.issuer_site_id is not distinct from v_row.issuer_site_id
          and x.target = v_row.target and x.format_id = v_row.format_id) then
    raise exception 'this issuer already has a profile for this format' using errcode = 'DKX05', detail = 'profile_taken';
  end if;
  update public.accounting_export_profiles
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'accounting_export_profile_retire', v_digest, v_out);
end;
$fn$;
revoke execute on function public.accounting_export_profile_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.accounting_export_profile_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

-- ── the export log names the profile the export started from ──────────────────────────────────────────────
-- audience: all row readers
alter table public.book_exports
  add column if not exists profile_id uuid references public.accounting_export_profiles (id);
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;

-- restates 0693 (record_book_export_v1): one defaulted parameter, the profile the export started from
drop function if exists public.record_book_export_v1(uuid, text, date, date, text, bigint, integer, integer, jsonb);
create or replace function public.record_book_export_v1(
  p_workspace_id uuid, p_format_id text, p_from date, p_to date, p_sha256 text, p_bytes bigint, p_rows integer, p_documents integer,
  p_declared jsonb default '{}'::jsonb, p_profile_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  e public.book_exports;
  v_closed boolean;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = 'DKN01'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  -- The client logs every accounting export it makes; a space that keeps
  -- neither accounting periods nor accounting transfers logs nothing.
  if not (public.feature_effective(p_workspace_id, 'accountingPeriods')
          or public.feature_effective(p_workspace_id, 'accountingConnectors')) then
    return jsonb_build_object('logged', false);
  end if;
  if not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'you may not export the books' using errcode = 'DKN01';
  end if;
  if p_to < p_from then raise exception 'the period ends before it starts' using errcode = 'DKG07', detail = 'period_order'; end if;
  -- a profile of the business, active or retired since
  if p_profile_id is not null and not exists (
       select 1 from public.accounting_export_profiles x where x.id = p_profile_id and x.workspace_id = p_workspace_id) then
    raise exception 'accounting_export_profile_unknown' using errcode = 'DKX05', detail = 'accounting_export_profile_unknown';
  end if;
  -- closed when every day of the export lies inside closed periods
  select not exists (
      select 1 from generate_series(p_from, p_to, make_interval(days => 1)) d
       where not public.book_period_closed(p_workspace_id, d::date)) into v_closed;
  insert into public.book_exports
    (workspace_id, format_id, period_from, period_to, sha256, byte_count, row_count, document_count,
     closed_period, exported_by_member_id, profile_id)
  values (p_workspace_id, btrim(p_format_id), p_from, p_to, lower(p_sha256), p_bytes, p_rows, p_documents,
          v_closed, v_me, p_profile_id)
  returning * into e;
  -- #3336 -- what this server established (the actor, the bytes' digest, the
  -- counts) beside what the client declared about its renderer, kept apart
  perform public.record_provenance(p_workspace_id, 'book_export', e.id,
    jsonb_build_object('exported_by_member_id', v_me, 'format_id', btrim(p_format_id)),
    case when jsonb_typeof(p_declared) = 'object' then p_declared else '{}'::jsonb end,
    jsonb_build_object('sha256', lower(p_sha256), 'bytes', p_bytes, 'rows', p_rows, 'documents', p_documents));
  return jsonb_build_object('logged', true, 'id', e.id, 'closed_period', e.closed_period, 'exported_at', e.exported_at);
end;
$fn$;
revoke execute on function public.record_book_export_v1(uuid, text, date, date, text, bigint, integer, integer, jsonb, uuid) from public, anon;
grant execute on function public.record_book_export_v1(uuid, text, date, date, text, bigint, integer, integer, jsonb, uuid) to authenticated;

-- ── the table joins the business's export ─────────────────────────────────────────────────────────────
-- restates 1018 (export_workspace_records), from the live definition
CREATE OR REPLACE FUNCTION public.export_workspace_records(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tables text[] := array[
    -- configuration, readable (the XML stays the re-importable copy)
    'sites', 'fee_bands', 'packages', 'credit_products', 'vat_rates',
    'accessories', 'seat_accessories', 'closure_days', 'validation_policies',
    'workspace_roles', 'workspace_role_members', 'workspace_field_definitions',
    'workspace_field_values', 'number_sequences', 'charging_stations',
    'plan_images', 'setting_values',
    -- member accounts
    'member_credits', 'member_credit_uses', 'price_negotiations',
    'quota_extensions', 'usage_records', 'invoice_matches', 'invoice_reminders',
    'invoice_dunning_holds', 'tax_exemption_certificates',
    -- purchases, premises, assets, books
    'suppliers', 'purchase_documents', 'purchase_lines', 'purchase_obligations',
    'outgoing_payments', 'expense_schedules', 'expense_occurrences',
    'expense_repartitions', 'premises_leases', 'lease_terms',
    'lease_settlements', 'room_rentals', 'room_rental_fees', 'workspace_assets',
    'asset_valuation_batches', 'asset_valuation_rows', 'book_profiles',
    'book_accounts', 'book_mappings', 'book_periods', 'vat_declarations',
    'einvoice_inbox',
    -- people the space is accountable to
    'guest_participations', 'rights_requests',
    -- #3307 the orders to the suppliers
    'purchase_orders', 'purchase_order_lines', 'purchase_order_sends',
    'purchase_order_receipts', 'purchase_order_receipt_lines',
    -- #3308 the passes the space sells and the passes it sold
    'guest_pass_offers', 'guest_passes',
    -- #3824 the goods ledger
    'item_units', 'item_codes', 'stock_locations', 'stock_lots', 'stock_movements',
    'stock_balances',
    -- #4362 the tags bound to items, places and pieces, and the named pieces
    'stock_tags', 'stock_tagged_units', 'stock_movement_units',
    'stock_handling_units', 'stock_handling_unit_lines', 'stock_handling_unit_pieces', 'stock_movement_handling_units',
    'stock_repacks', 'stock_repack_lines',
    -- #4184 the counter's receipts, their lines and their tenders
    'counter_receipts', 'counter_receipt_lines', 'counter_tenders', 'counter_refunds',
    -- #4367 the tills, their sessions, the cash entries and the day closes
    'counter_tills', 'counter_till_sessions', 'counter_cash_entries', 'counter_day_closes',
    -- #4373 the sales a till made offline, as the server received them
    'counter_offline_sales',
    -- #4164 the billing identity of each customer the business invoices
    'billing_parties',
    -- #4166 the customer quotes, their revisions, the decisions the issuer recorded and
    -- the conversions into invoices
    'customer_quotes', 'customer_quote_revisions', 'customer_quote_decisions',
    'customer_quote_conversions',
    -- #4169 the variants and the supplier's article
    'item_dimensions', 'item_dimension_values', 'item_variants', 'item_variant_values',
    'supplier_item_mappings',
    -- #4171 what was put away from a delivery
    'stock_receipt_allocations',
    -- #4170 the transfers between sites and what each loaded
    'stock_transfers', 'stock_transfer_lines',
    -- #4294 the reorder points
    'stock_reorder_points', 'item_groups', 'item_group_history',
    -- #4172 the returns, and what each line reversed
    'stock_returns', 'stock_reversals',
    -- #4172 the counts and their decisions
    'stock_counts',
    -- #4295 the plans, the tasks and their lines
    'stock_count_plans', 'stock_count_tasks', 'stock_count_task_lines',
    -- #4178 the engagements of the services ordered, their steps and the invoice
    -- lines that billed a direct commitment
    'service_fulfilments', 'service_fulfilment_transitions', 'service_fulfilment_invoice_links',
    -- #4436 the track IDs frozen on the goods lines of an issued invoice
    'invoice_line_tracks',
    -- #4442 the units of measure of the business and their conversions
    'workspace_units', 'unit_conversions', 'expense_categories', 'supplier_contact_roles', 'supplier_contacts', 'payment_term_profiles', 'service_categories', 'accounting_export_profiles',
    -- #4476 the copies printed of a counter receipt
    'counter_receipt_copies'];
  v_left_out text[] := public.system_column_names() || array['workspace_id', 'source_xml'];
  v_table text;
  v_columns text[];
  v_rows jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace''s data reads its records'
      using errcode = 'DKN01';
  end if;
  foreach v_table in array v_tables loop
    -- the sessions, their entries and the day closes carry the expected cash and the differences: the finances' to export
    if v_table in ('counter_till_sessions', 'counter_cash_entries', 'counter_day_closes', 'counter_offline_sales', 'invoice_line_tracks') and not public.has_permission(p_workspace_id, 'viewFinances') then
      continue;
    end if;
    select array_agg(c.column_name::text order by c.ordinal_position) into v_columns
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = v_table
       and c.column_name <> all (v_left_out);
    execute format(
      'select coalesce(jsonb_agg(jsonb_build_array(%s) order by created_datetime), ''[]''::jsonb)
         from public.%I where workspace_id = $1',
      (select string_agg(format('%I', c), ', ') from unnest(v_columns) c), v_table)
      into v_rows using p_workspace_id;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'table', v_table, 'columns', to_jsonb(v_columns), 'rows', v_rows));
  end loop;
  return v_out;
end;
$function$;
revoke execute on function public.export_workspace_records(uuid) from public, anon;

-- ── the builtin association template writes the feature flags: it names every feature of the tree, accountingExportProfiles (#4532) among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1025
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- ── the setup levels name accountingExportProfiles (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1025
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1027);
