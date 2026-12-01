-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (the list of tables the workspace export writes whole changes from an array in the function to rows the same function
-- reads; the answer is unchanged; nothing is dropped)
--
-- #4396 (step 2) -- the tables the export writes are ROWS. `export_workspace_records()` was restated whole by every
-- migration that added a table to the export (35 times), for a net change of one name in its array. It now reads
-- `export_tables`, filled here in the array's order, and a lane that adds a table carries its one row between the
-- markers below (workspace_export_coverage_test reads every block, in migration order, and requires the tables
-- `workspaceExportSources` writes whole). The function itself is restated only when its logic changes.
--
--   * `export_tables(table_name, required_permission, ord)`: one row per table, in the order the export writes them
--     (`ord`, an identity: a table added later comes last, as it was appended to the array). `required_permission` is
--     the right, beyond exportData, an export needs to include the table: viewFinances for the till's cash and the track
--     IDs, workspaceSettings for the filing profiles and the privacy records -- the two checks the function carried by
--     name. Global configuration, read only by the export (a definer); no client reads or writes it.
--   * `export_workspace_records(ws)` answers the same jsonb as before, table for table, in the same order, leaving out
--     the same tables for whoever lacks their right (pinned before and after on the dev project, rolled back).

create table public.export_tables (
  table_name text primary key check (table_name ~ '^[a-z_][a-z0-9_]*$'),
  required_permission text check (required_permission is null or required_permission ~ '^[a-z][A-Za-z]*$'),
  ord bigint generated always as identity unique
);
select public.ensure_system_columns('export_tables');
select public.ensure_table_guards('public.export_tables');

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('sites', null),
('fee_bands', null),
('packages', null),
('credit_products', null),
('vat_rates', null),
('accessories', null),
('seat_accessories', null),
('closure_days', null),
('validation_policies', null),
('workspace_roles', null),
('workspace_role_members', null),
('workspace_field_definitions', null),
('workspace_field_values', null),
('number_sequences', null),
('charging_stations', null),
('plan_images', null),
('setting_values', null),
('member_credits', null),
('member_credit_uses', null),
('price_negotiations', null),
('quota_extensions', null),
('usage_records', null),
('invoice_matches', null),
('invoice_reminders', null),
('invoice_dunning_holds', null),
('tax_exemption_certificates', null),
('suppliers', null),
('purchase_documents', null),
('purchase_lines', null),
('purchase_obligations', null),
('outgoing_payments', null),
('expense_schedules', null),
('expense_occurrences', null),
('expense_repartitions', null),
('premises_leases', null),
('lease_terms', null),
('lease_settlements', null),
('room_rentals', null),
('room_rental_fees', null),
('workspace_assets', null),
('asset_valuation_batches', null),
('asset_valuation_rows', null),
('book_profiles', null),
('book_accounts', null),
('book_mappings', null),
('book_periods', null),
('vat_declarations', null),
('einvoice_inbox', null),
('guest_participations', null),
('rights_requests', null),
('purchase_orders', null),
('purchase_order_lines', null),
('purchase_order_sends', null),
('purchase_order_receipts', null),
('purchase_order_receipt_lines', null),
('guest_pass_offers', null),
('guest_passes', null),
('item_units', null),
('item_codes', null),
('stock_locations', null),
('stock_lots', null),
('stock_movements', null),
('stock_balances', null),
('stock_tags', null),
('stock_tagged_units', null),
('stock_movement_units', null),
('stock_handling_units', null),
('stock_handling_unit_lines', null),
('stock_handling_unit_pieces', null),
('stock_movement_handling_units', null),
('stock_repacks', null),
('stock_repack_lines', null),
('counter_receipts', null),
('counter_receipt_lines', null),
('counter_tenders', null),
('counter_refunds', null),
('counter_tills', null),
('counter_till_sessions', 'viewFinances'),
('counter_cash_entries', 'viewFinances'),
('counter_day_closes', 'viewFinances'),
('counter_offline_sales', 'viewFinances'),
('billing_parties', null),
('customer_quotes', null),
('customer_quote_revisions', null),
('customer_quote_decisions', null),
('customer_quote_conversions', null),
('item_dimensions', null),
('item_dimension_values', null),
('item_variants', null),
('item_variant_values', null),
('supplier_item_mappings', null),
('stock_receipt_allocations', null),
('stock_transfers', null),
('stock_transfer_lines', null),
('stock_reorder_points', null),
('item_groups', null),
('item_group_history', null),
('stock_returns', null),
('stock_reversals', null),
('stock_counts', null),
('stock_count_plans', null),
('stock_count_tasks', null),
('stock_count_task_lines', null),
('service_fulfilments', null),
('service_fulfilment_transitions', null),
('service_fulfilment_invoice_links', null),
('invoice_line_tracks', 'viewFinances'),
('workspace_units', null),
('unit_conversions', null),
('expense_categories', null),
('supplier_contact_roles', null),
('supplier_contacts', null),
('payment_term_profiles', null),
('service_categories', null),
('accounting_export_profiles', null),
('vat_filing_profiles', 'workspaceSettings'),
('retention_policies', 'workspaceSettings'),
('privacy_data_stores', 'workspaceSettings'),
('counter_receipt_copies', null);
-- END EXPORT TABLE ROWS

-- restates 1038 (export_workspace_records): the tables and their rights read from export_tables
create or replace function public.export_workspace_records(p_workspace_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_left_out text[] := public.system_column_names() || array['workspace_id', 'source_xml'];
  v_table text;
  v_permission text;
  v_columns text[];
  v_rows jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace''s data reads its records'
      using errcode = 'DKN01';
  end if;
  for v_table, v_permission in select t.table_name, t.required_permission from public.export_tables t order by t.ord loop
    -- a table some right guards (the till's cash, the track IDs, the filing profiles, the privacy records) is left out
    -- of an export for whoever lacks that right
    if v_permission is not null and not public.has_permission(p_workspace_id, v_permission) then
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
$fn$;
revoke execute on function public.export_workspace_records(uuid) from public, anon;
grant execute on function public.export_workspace_records(uuid) to authenticated, service_role;

select public.set_deskilo_schema_version(1047);
