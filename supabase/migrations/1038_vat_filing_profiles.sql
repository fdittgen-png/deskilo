-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; vat_declarations.filer with a default; save_vat_declaration, vat_declarations_guard and export_workspace_records restated
--  whole from their live definitions, export_workspace_records, the builtin template and the setup levels from 1036's text; the template
--  field registry follows in 1039)
--
-- #4533 (FIN-13, #4500 package 4) -- who files a VAT return is kept per business and country, dated, and frozen on each return.
--   * vat_filing_profiles(workspace_id, country_code, valid_from, tax_office, tax_office_code, tax_number, period, facts, retired_at): the
--     filer's facts with the day they apply from. The country's own facts are checked by key and shape by vat_filing_facts_check: the
--     Italian declarant (declarant_fiscal_code, declarant_role) and the Spanish flags (monthly_refund, immediate_supply,
--     cash_criterion_recipient); which of them a country files is its add-on's to say. A change is a new row with a later valid_from, so the history stays; a row is never changed or deleted, only
--     retired, and saving again for the same country and day retires the row it replaces. One active row per country and day.
--   * vat_filing_profile_at(business, country, day) is the one reader of the profile in force on a day.
--   * vat_filing_profile_save_v1 and vat_filing_profile_retire_v1 are the commands, for the right workspaceSettings and the feature
--     vatFilingProfiles (a child of vatDeclarations). A profile is read by whoever holds workspaceSettings.
--   * vat_declarations.filer: save_vat_declaration writes into it the business's identity as it stands (name, address, VAT and legal
--     identifiers, country, the tax-point choice) and which profile row was in force on the period's last day (vat_return_filer): its
--     id and day only. A profile row never changes, so the reference is frozen; its facts (the tax number, the Italian declarant's
--     fiscal code) stay readable only under the profiles' own right, workspaceSettings, while a return is read under viewFinances. A prepared return
--     takes it again each time it is prepared again; a filed return never changes (vat_declarations_guard keeps the filer with the
--     figures). A return prepared before this migration keeps an empty filer: the app says its facts were not recorded.
--   * The table joins the business's export for whoever also holds workspaceSettings, the right its rows are read under; so do 1036's
--     retention policies and data stores, read under the same right.
-- A refusal carries DKV03 (checked free in lib/core/codes/dk_code.dart; its words are the app's), its detail naming the reason.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('vatFilingProfiles', 'vatDeclarations', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

create table public.vat_filing_profiles (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  valid_from date not null,
  tax_office text not null default '' check (char_length(tax_office) <= 120),
  tax_office_code text not null default '' check (char_length(tax_office_code) <= 60),
  tax_number text not null default '' check (char_length(tax_number) <= 40),
  period text not null default '' check (period in ('', 'month', 'quarter', 'annual')),
  facts jsonb not null default '{}'::jsonb check (jsonb_typeof(facts) = 'object'),
  retired_at timestamptz
);
select public.ensure_system_columns('vat_filing_profiles');
create unique index vat_filing_profiles_active on public.vat_filing_profiles (workspace_id, country_code, valid_from)
  where retired_at is null;
select public.ensure_table_guards('public.vat_filing_profiles', array['workspaceSettings']);

-- the rules of a row: never deleted (but with its business), and nothing of it changes but whether it is retired
create or replace function public.vat_filing_profiles_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'a filing profile is retired, never deleted' using errcode = 'DKV03', detail = 'profile_fixed';
  end if;
  if (new.workspace_id, new.country_code, new.valid_from, new.tax_office, new.tax_office_code, new.tax_number, new.period, new.facts)
     is distinct from
     (old.workspace_id, old.country_code, old.valid_from, old.tax_office, old.tax_office_code, old.tax_number, old.period, old.facts) then
    raise exception 'a filing profile never changes: a change is a new row with its own date' using errcode = 'DKV03', detail = 'profile_fixed';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.vat_filing_profiles_guard() from public, anon, authenticated;
create trigger vat_filing_profiles_rules before update or delete on public.vat_filing_profiles
  for each row execute function public.vat_filing_profiles_guard();

-- the facts a country files, each by its key and shape, or the refusal that names what is wrong. Which of them a country files is its
-- add-on's to say (the app asks and keeps only those); the server keeps what each one is.
create or replace function public.vat_filing_facts_check(p_facts jsonb)
returns void language plpgsql immutable set search_path = public as $fn$
declare
  v_key text;
begin
  if p_facts is null or jsonb_typeof(p_facts) <> 'object' then
    raise exception 'the facts of a filing profile are an object' using errcode = 'DKV03', detail = 'facts_malformed';
  end if;
  for v_key in select jsonb_object_keys(p_facts) loop
    if v_key in ('monthly_refund', 'immediate_supply', 'cash_criterion_recipient') then
      if jsonb_typeof(p_facts -> v_key) <> 'boolean' then
        raise exception 'a filing flag is yes or no' using errcode = 'DKV03', detail = 'facts_malformed';
      end if;
    elsif v_key = 'declarant_fiscal_code' then
      if coalesce(p_facts ->> v_key, '') !~ '^([A-Z0-9]{16}|[0-9]{11})?$' then
        raise exception 'a declarant''s fiscal code has 16 letters and digits, or 11 digits' using errcode = 'DKV03', detail = 'facts_malformed';
      end if;
    elsif v_key = 'declarant_role' then
      if coalesce(p_facts ->> v_key, '') !~ '^([0-9]{1,2})?$' then
        raise exception 'the declarant role is its code' using errcode = 'DKV03', detail = 'facts_malformed';
      end if;
    else
      raise exception 'no VAT file states the fact %', v_key using errcode = 'DKV03', detail = 'facts_malformed';
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.vat_filing_facts_check(jsonb) from public, anon, authenticated;

-- the profile in force on a day: the latest active row of the country that applies from it or before
create or replace function public.vat_filing_profile_at(p_workspace_id uuid, p_country text, p_day date)
returns public.vat_filing_profiles language sql stable set search_path = public as $fn$
  select p.* from public.vat_filing_profiles p
   where p.workspace_id = p_workspace_id and p.country_code = p_country and p.retired_at is null and p.valid_from <= p_day
   order by p.valid_from desc
   limit 1
$fn$;
revoke execute on function public.vat_filing_profile_at(uuid, text, date) from public, anon, authenticated;

-- what a return records of who files it: the business as it stands, and the profile in force on the period's last day
create or replace function public.vat_return_filer(p_workspace_id uuid, p_period_end date)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_profile public.vat_filing_profiles;
begin
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_profile := public.vat_filing_profile_at(p_workspace_id, coalesce(v_ws.country_code, ''), p_period_end);
  return jsonb_build_object(
    'recorded_at', now(),
    'country_code', coalesce(v_ws.country_code, ''),
    'name', coalesce(v_ws.name, ''),
    'street', coalesce(v_ws.street, ''),
    'postal_code', coalesce(v_ws.postal_code, ''),
    'city', coalesce(v_ws.city, ''),
    'vat_id', coalesce(v_ws.vat_id, ''),
    'legal_id', coalesce(v_ws.legal_id, ''),
    'vat_tax_point', coalesce(v_ws.invoice_legal ->> 'vat_tax_point', ''),
    -- the profile by its row (never changed, only retired: the reference is as frozen as a copy), so its facts stay readable only by
    -- whoever reads the profiles; a return is read under viewFinances
    'profile', case when v_profile.id is null then null else jsonb_build_object('id', v_profile.id, 'valid_from', v_profile.valid_from) end);
end;
$fn$;
revoke execute on function public.vat_return_filer(uuid, date) from public, anon, authenticated;

create or replace function public.vat_filing_profile_save_v1(p_workspace_id uuid, p_request_id uuid, p_profile jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_country text;
  v_from date;
  v_period text;
  v_facts jsonb;
  v_row public.vat_filing_profiles;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'vatFilingProfiles', 'not allowed to maintain the VAT filing profiles', 'the VAT filing profiles are off');
  if p_profile is null or jsonb_typeof(p_profile) <> 'object' then
    raise exception 'a filing profile is an object' using errcode = 'DKV03', detail = 'profile_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_profile::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'vat_filing_profile_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_country := upper(btrim(coalesce(p_profile ->> 'country_code', '')));
  v_period := btrim(coalesce(p_profile ->> 'period', ''));
  v_facts := coalesce(p_profile -> 'facts', '{}'::jsonb);
  if v_country !~ '^[A-Z]{2}$' or coalesce(p_profile ->> 'valid_from', '') !~ '^\d{4}-\d{2}-\d{2}$'
     or v_period not in ('', 'month', 'quarter', 'annual')
     or char_length(coalesce(p_profile ->> 'tax_office', '')) > 120
     or char_length(coalesce(p_profile ->> 'tax_office_code', '')) > 60
     or char_length(coalesce(p_profile ->> 'tax_number', '')) > 40 then
    raise exception 'a filing profile names a country, the day it applies from and facts within their lengths' using errcode = 'DKV03', detail = 'profile_malformed';
  end if;
  v_from := (p_profile ->> 'valid_from')::date;
  perform public.vat_filing_facts_check(v_facts);
  -- saving again for the same country and day replaces that row: it is retired, the new one is the active one
  update public.vat_filing_profiles set retired_at = now()
   where workspace_id = p_workspace_id and country_code = v_country and valid_from = v_from and retired_at is null;
  insert into public.vat_filing_profiles (workspace_id, country_code, valid_from, tax_office, tax_office_code, tax_number, period, facts)
  values (p_workspace_id, v_country, v_from, btrim(coalesce(p_profile ->> 'tax_office', '')), btrim(coalesce(p_profile ->> 'tax_office_code', '')),
          btrim(coalesce(p_profile ->> 'tax_number', '')), v_period, v_facts)
  returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'country_code', v_row.country_code, 'valid_from', v_row.valid_from, 'tax_office', v_row.tax_office,
                              'tax_office_code', v_row.tax_office_code, 'tax_number', v_row.tax_number, 'period', v_row.period,
                              'facts', v_row.facts, 'retired', false);
  return public.request_finish(p_workspace_id, p_request_id, 'vat_filing_profile_save', v_digest, v_out);
end;
$fn$;
revoke execute on function public.vat_filing_profile_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.vat_filing_profile_save_v1(uuid, uuid, jsonb) to authenticated;

create or replace function public.vat_filing_profile_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_row public.vat_filing_profiles;
  v_out jsonb;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'vatFilingProfiles', 'not allowed to maintain the VAT filing profiles', 'the VAT filing profiles are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'vat_filing_profile_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.vat_filing_profiles where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'vat_filing_profile_unknown' using errcode = 'DKV03', detail = 'vat_filing_profile_unknown';
  end if;
  -- bringing one back must not meet another active row of the same country and day
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.vat_filing_profiles x
        where x.workspace_id = p_workspace_id and x.retired_at is null and x.country_code = v_row.country_code
          and x.valid_from = v_row.valid_from) then
    raise exception 'this country already has a profile from that day' using errcode = 'DKV03', detail = 'profile_taken';
  end if;
  update public.vat_filing_profiles
     set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  v_out := jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null);
  return public.request_finish(p_workspace_id, p_request_id, 'vat_filing_profile_retire', v_digest, v_out);
end;
$fn$;
revoke execute on function public.vat_filing_profile_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.vat_filing_profile_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

-- ── a return keeps who files it ─────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.vat_declarations
  add column if not exists filer jsonb not null default '{}'::jsonb check (jsonb_typeof(filer) = 'object');
alter function public.system_columns_stamp() cost 100;

-- restates 0402 (vat_declarations_guard), from the live definition: the filer is kept with the figures
CREATE OR REPLACE FUNCTION public.vat_declarations_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_writer text := coalesce(current_setting('deskilo.vat_return_writer', true), '');
begin
  if tg_op = 'INSERT' then
    if new.status = 'filed' then
      perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'a VAT return is filed only through mark_vat_declaration_submitted');
    end if;
    if new.status = 'prepared' and v_writer <> 'compute:' || new.id then
      perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'the figures of a VAT return come only from compute_vat_return');
    end if;
    return new;
  end if;
  if old.status = 'filed'
     and (new.workspace_id, new.period_start, new.period_end, new.status,
          new.lines, new.total_net_cents, new.total_vat_cents, new.currency,
          new.invoice_count, new.number, new.submitted_at,
          new.submitted_channel, new.submitted_receipt, new.filer)
     is distinct from
         (old.workspace_id, old.period_start, old.period_end, old.status,
          old.lines, old.total_net_cents, old.total_vat_cents, old.currency,
          old.invoice_count, old.number, old.submitted_at,
          old.submitted_channel, old.submitted_receipt, old.filer) then
    perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'a filed VAT return is immutable');
  end if;
  if (new.number, new.submitted_at, new.submitted_channel, new.submitted_receipt)
     is distinct from
     (old.number, old.submitted_at, old.submitted_channel, old.submitted_receipt)
     or new.status is distinct from old.status then
    if not (new.status = 'filed' and v_writer = 'file:' || old.id)
       and not (new.status = 'prepared' and v_writer = 'compute:' || old.id
                and (new.number, new.submitted_at, new.submitted_channel,
                     new.submitted_receipt)
                    is not distinct from
                    (old.number, old.submitted_at, old.submitted_channel,
                     old.submitted_receipt)) then
      perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'a VAT return is filed only through mark_vat_declaration_submitted');
    end if;
  end if;
  if (new.workspace_id, new.period_start, new.period_end, new.lines,
      new.total_net_cents, new.total_vat_cents, new.currency, new.invoice_count, new.filer)
     is distinct from
     (old.workspace_id, old.period_start, old.period_end, old.lines,
      old.total_net_cents, old.total_vat_cents, old.currency, old.invoice_count, old.filer)
     and v_writer <> 'compute:' || old.id then
    perform public.refuse('DKV04', '{"reason": "return_guarded"}'::jsonb, 'the figures of a VAT return come only from compute_vat_return');
  end if;
  return new;
end;
$function$
;
revoke execute on function public.vat_declarations_guard() from public, anon, authenticated;

-- restates 0406 (save_vat_declaration), from the live definition: the return records its filer as it is prepared
CREATE OR REPLACE FUNCTION public.save_vat_declaration(p_workspace_id uuid, p_period_start date, p_period_end date, p_lines jsonb DEFAULT NULL::jsonb, p_total_net_cents integer DEFAULT NULL::integer, p_total_vat_cents integer DEFAULT NULL::integer, p_currency text DEFAULT NULL::text, p_invoice_count integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_existing public.vat_declarations;
  v_sum record;
  v_currency text;
  v_id uuid;
  v_filer jsonb;
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id
      and user_id = auth.uid() and status = 'active';
  if v_actor.id is null or not (v_actor.is_owner or coalesce(v_actor.co_owner, 'none') = 'active') then
    perform public.refuse('DKN01', '{"reason": "owner_only"}'::jsonb, 'only the owner files VAT declarations');
  end if;
  if not public.workspace_charges_vat(p_workspace_id) then
    perform public.refuse('DKV04', '{"reason": "not_vat_registered"}'::jsonb, 'the workspace is not VAT registered');
  end if;
  if p_period_start is null or p_period_end is null
     or p_period_end < p_period_start then
    perform public.refuse('DKV04', '{"reason": "period_invalid"}'::jsonb, 'invalid period');
  end if;

  select * into v_existing from public.vat_declarations
    where workspace_id = p_workspace_id
      and period_start = p_period_start and period_end = p_period_end
    for update;
  if v_existing.status = 'filed' then
    perform public.refuse('DKV04', '{"reason": "already_filed"}'::jsonb, 'declaration already filed for this period');
  end if;
  if public.vat_period_overlaps_filed(p_workspace_id, p_period_start, p_period_end) then
    perform public.refuse('DKV04', '{"reason": "overlaps_filed"}'::jsonb, 'this period overlaps a filed return: its changes are declared as corrections of the next period');
  end if;

  select * into v_sum
    from public.vat_return_summary(p_workspace_id, p_period_start, p_period_end);
  select coalesce(w.currency_code, '') into v_currency
    from public.workspaces w where w.id = p_workspace_id;
  v_filer := public.vat_return_filer(p_workspace_id, p_period_end);

  if v_existing.id is not null then
    perform set_config('deskilo.vat_return_writer', 'compute:' || v_existing.id, true);
    update public.vat_declarations
       set status = 'prepared',
           lines = v_sum.lines,
           total_net_cents = v_sum.total_net_cents,
           total_vat_cents = v_sum.total_vat_cents,
           currency = v_currency,
           invoice_count = v_sum.invoice_count,
           filer = v_filer,
           created_at = now()
     where id = v_existing.id;
    perform set_config('deskilo.vat_return_writer', '', true);
    return v_existing.id;
  end if;

  v_id := gen_random_uuid();
  perform set_config('deskilo.vat_return_writer', 'compute:' || v_id, true);
  insert into public.vat_declarations
      (id, workspace_id, period_start, period_end, status, lines,
       total_net_cents, total_vat_cents, currency, invoice_count,
       created_by_name, filer)
    values
      (v_id, p_workspace_id, p_period_start, p_period_end, 'prepared',
       v_sum.lines, v_sum.total_net_cents, v_sum.total_vat_cents,
       v_currency, v_sum.invoice_count,
       coalesce((select display_name from public.profiles
                  where id = auth.uid()), ''), v_filer);
  perform set_config('deskilo.vat_return_writer', '', true);
  return v_id;
end;
$function$
;
revoke execute on function public.save_vat_declaration(uuid, date, date, jsonb, integer, integer, text, integer) from public, anon;
grant execute on function public.save_vat_declaration(uuid, date, date, jsonb, integer, integer, text, integer) to authenticated;

-- ── the table joins the business's export ─────────────────────────────────────────────────────────────
-- restates 1036 (export_workspace_records), from its text: vat_filing_profiles beside the tables it lists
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
    'workspace_units', 'unit_conversions', 'expense_categories', 'supplier_contact_roles', 'supplier_contacts', 'payment_term_profiles', 'service_categories', 'accounting_export_profiles', 'vat_filing_profiles', 'retention_policies', 'privacy_data_stores',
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
    -- #4533, #4534: the filing profiles (the tax number, the declarant's fiscal code), the retention policies and the data stores are read
    -- only under workspaceSettings: an export for whoever may not read them leaves them out
    if v_table in ('vat_filing_profiles', 'retention_policies', 'privacy_data_stores') and not public.has_permission(p_workspace_id, 'workspaceSettings') then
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

-- ── the builtin association template writes the feature flags: it names every feature of the tree, vatFilingProfiles (#4533) among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1036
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
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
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

-- ── the setup levels name vatFilingProfiles (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1036
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1038);
