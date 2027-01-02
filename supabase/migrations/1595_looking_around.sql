-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions and tables; an app of the last release sends no such header and asks for none of them)
--
-- Looking around in made-up businesses, without an account (#5760). The operator marks a test business at rest as shown. A visitor
-- stays nobody: each of their calls carries the header x-deskilo-look with the business, whose eyes (owner or member) and the number
-- of the visit. mcp_pre_request, which PostgREST runs before every call, reads it. If all is in order, it puts on the made-up
-- person for this one call, and the rest of the transaction can only read.
--
-- Why nothing changes:
--   1. the transaction is read-only, so Postgres itself refuses every insert, update, delete and new number, also inside a
--      function; once the first query has run nobody can switch it back;
--   2. the business is at rest, and business_rest_guard refuses behind it;
--   3. only what stands in look_readings is let through: a new table or function is closed until somebody writes it there;
--   4. files, live messages, the sign-in and the server functions never see the header: for them a visitor has no account.
--
-- No rule for reading is changed. The same rules answer the same person as if that person asked. What holds keys, codes,
-- invitations and connections gets one restrictive policy more, and so do the profiles of people outside the shown businesses.
--
-- No function here is open to anon. The header is what opens the way: look_begin changes the role of the call to authenticated before
-- it asks look_answer, which refuses anybody who is signed in.
--
-- A read is a read-only transaction from its start, so it cannot be counted. What is counted are the visits, which begin with a call that
-- writes: for each address and for all together. Within a visit the number of calls at the same time is held by advisory locks, which work
-- in a read-only transaction too. A call that finds no free place is refused at once and never waits, so it keeps no connection busy.

create function pg_temp.look_patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.look_patch(text, text[]) from public, anon;

-- ── 1. what is kept ─────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('instance.look_visit_minutes', 'int', '30'::jsonb, 5, 240, 'minutes', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: visitors of the examples must not be felt by the businesses of the same server', 'How long one visit of the example businesses lasts before it has to begin anew.'),
('instance.look_visits_per_visitor', 'int', '20'::jsonb, 1, 500, 'visits', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: visitors of the examples must not be felt by the businesses of the same server', 'How many visits of the example businesses one address may begin in a day.'),
('instance.look_visits_per_day', 'int', '1000'::jsonb, 0, 100000, 'visits', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: visitors of the examples must not be felt by the businesses of the same server', 'How many visits of the example businesses this server lets in on a day, all visitors together. 0 lets nobody in.'),
('instance.look_calls_at_once', 'int', '4'::jsonb, 1, 20, 'requests', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: visitors of the examples must not be felt by the businesses of the same server', 'How many calls of all visitors together the server answers at the same time.'),
('instance.look_in_search_engines', 'bool', 'false'::jsonb, null, null, '', 'diagnostics', array['platform'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: visitors of the examples must not be felt by the businesses of the same server', 'Whether search engines may list the pages of the examples.')
on conflict (key) do nothing;
-- END GENERATED SEED

create table public.look_scenarios (
  key text primary key check (key ~ '^[a-z0-9][a-z0-9-]{1,39}$'),
  file jsonb not null check (jsonb_typeof(file) = 'object' and octet_length(file::text) <= 200000),
  saved_at timestamptz not null default now(),
  saved_by uuid
);
comment on table public.look_scenarios is
  'The scenarios of this server that visitors look at, each as the file it came from: country, currency, language, time zone, days, and a few sentences about each of its businesses.';
select public.ensure_system_columns('look_scenarios');
-- audience: no signed-in person
select public.ensure_table_guards('public.look_scenarios');
revoke all on public.look_scenarios from public, anon, authenticated;

create table public.shown_businesses (
  workspace_id uuid primary key references public.businesses_at_rest(workspace_id) on delete cascade,
  scenario_key text not null references public.look_scenarios(key) on delete cascade,
  owner_user uuid not null,
  member_user uuid,
  related uuid[] not null default '{}',
  shown_at timestamptz not null default now(),
  shown_by uuid,
  constraint shown_businesses_two_people check (owner_user is distinct from member_user)
);
create index shown_businesses_scenario on public.shown_businesses (scenario_key);
comment on table public.shown_businesses is
  'The test businesses at rest that visitors without an account may look at. The row goes with the rest: a business that is woken is shown no longer.';
comment on column public.shown_businesses.owner_user is 'The made-up person whose sight a visitor gets as the owner.';
comment on column public.shown_businesses.member_user is 'The made-up person whose sight a visitor gets as a member; empty: this business has none to lend it.';
comment on column public.shown_businesses.related is
  'The businesses its records name. While one of them is not shown, this one is closed for visitors, so that no paper names a business nobody may see.';
select public.ensure_system_columns('shown_businesses');
-- audience: no signed-in person
select public.ensure_table_guards('public.shown_businesses', array['workspaceSettings']);
revoke all on public.shown_businesses from public, anon, authenticated;

create table public.look_days (
  day date primary key,
  salt uuid default gen_random_uuid(),
  visitors integer not null default 0 check (visitors >= 0),
  visits integer not null default 0 check (visits >= visitors)
);
comment on table public.look_days is
  'How many visitors looked around on a day and how often. No address: what told two visitors apart is gone with the day.';
select public.ensure_system_columns('look_days');
-- audience: no signed-in person
select public.ensure_table_guards('public.look_days');
revoke all on public.look_days from public, anon, authenticated;

create table public.look_visits (
  id uuid primary key default gen_random_uuid(),
  day date not null references public.look_days(day) on delete cascade,
  caller text not null,
  ends_at timestamptz not null
);
create index look_visits_of_a_day on public.look_visits (day, caller);
comment on table public.look_visits is
  'The visits that run or began today. caller is a fingerprint of the address with the salt of the day; the row goes when the day and the visit are over.';
select public.ensure_system_columns('look_visits');
-- audience: no signed-in person
select public.ensure_table_guards('public.look_visits');
revoke all on public.look_visits from public, anon, authenticated;

create table public.look_readings (
  kind text not null check (kind in ('table', 'function')),
  name text not null check (name ~ '^[a-z_][a-z0-9_]*$'),
  primary key (kind, name)
);
comment on table public.look_readings is
  'What a visitor of a shown business may read. A table or function that is not here is refused, so a new one is closed until a migration adds its row.';
select public.ensure_system_columns('look_readings');
-- audience: no signed-in person
select public.ensure_table_guards('public.look_readings');
revoke all on public.look_readings from public, anon, authenticated;

-- BEGIN LOOK READINGS (one row for each; keys, codes, invitations, connections, the assistant and the server itself are never added)
insert into public.look_readings (kind, name) values
('table', 'accessories'), ('table', 'accounting_export_profiles'), ('table', 'bank_accounts'),
('table', 'bank_line_payment_reversals'), ('table', 'book_exports'), ('table', 'business_kinds'),
('table', 'charging_stations'), ('table', 'closure_days'), ('table', 'conversation_participants'),
('table', 'counter_cash_reasons'), ('table', 'counter_country_operations'), ('table', 'counter_day_closes'),
('table', 'counter_journal_entries'), ('table', 'counter_journal_keys'), ('table', 'counter_receipt_lines'),
('table', 'counter_receipts'), ('table', 'counter_refunds'), ('table', 'counter_tenders'),
('table', 'counter_till_sessions'), ('table', 'counter_tills'), ('table', 'credit_note_refunds'),
('table', 'credit_products'), ('table', 'customer_order_invoicings'), ('table', 'customer_orders'),
('table', 'customer_quote_conversions'), ('table', 'data_access_log'), ('table', 'desks'),
('table', 'document_exchange_rates'), ('table', 'einvoice_deliveries'), ('table', 'einvoice_inbox'),
('table', 'event_decisions'), ('table', 'events'), ('table', 'exchange_rate_sources'),
('table', 'expense_categories'), ('table', 'expense_occurrences'), ('table', 'expense_repartitions'),
('table', 'expense_schedules'), ('table', 'fee_bands'), ('table', 'goods_deliveries'),
('table', 'goods_delivery_lines'), ('table', 'guest_pass_offers'), ('table', 'guest_passes'),
('table', 'installation_identity'), ('table', 'invoice_dunning_holds'), ('table', 'invoice_match_payments'),
('table', 'invoice_matches'), ('table', 'invoice_originals'), ('table', 'invoice_reminders'),
('table', 'invoice_transmissions'), ('table', 'invoices'), ('table', 'item_dimension_values'),
('table', 'item_dimensions'), ('table', 'item_variants'), ('table', 'ledger_credit_moves'),
('table', 'ledger_entries'), ('table', 'levels'), ('table', 'member_notes'), ('table', 'member_period_terms'),
('table', 'member_term_changes'), ('table', 'members'), ('table', 'number_sequences'), ('table', 'offices'),
('table', 'organisation_houses'), ('table', 'organisations'), ('table', 'packages'), ('table', 'payment_intents'),
('table', 'payment_term_profiles'), ('table', 'personal_invoice_group_items'), ('table', 'personal_invoice_groups'),
('table', 'plan_images'), ('table', 'plans'), ('table', 'price_rule_fallbacks'), ('table', 'price_rule_lines'),
('table', 'privacy_data_stores'), ('table', 'profile_birthdays'), ('table', 'profiles'),
('table', 'provider_settlement_reviews'), ('table', 'purchase_documents'), ('table', 'purchase_order_receipts'),
('table', 'purchase_order_sends'), ('table', 'purchase_orders'), ('table', 'purchase_sources'),
('table', 'record_joinings'), ('table', 'reminder_email_sends'), ('table', 'reservation_charges'),
('table', 'reservations'), ('table', 'retention_policies'), ('table', 'rights_requests'),
('table', 'seat_accessories'), ('table', 'seats'), ('table', 'service_categories'),
('table', 'service_category_practitioners'), ('table', 'service_category_rooms'), ('table', 'services'),
('table', 'session_bookings'), ('table', 'session_change_sets'), ('table', 'session_entitlement_products'),
('table', 'session_entitlements'), ('table', 'session_leaders'), ('table', 'session_practitioner_billing_customers'),
('table', 'session_practitioner_hours'), ('table', 'session_practitioner_services'),
('table', 'session_practitioner_travel'), ('table', 'session_practitioners'), ('table', 'session_room_kinds'),
('table', 'session_rooms'), ('table', 'session_settings'), ('table', 'session_subscriptions'),
('table', 'session_timetable_entries'), ('table', 'sessions'), ('table', 'sites'),
('table', 'standalone_invoice_drafts'), ('table', 'stock_count_plans'), ('table', 'stock_location_kinds'),
('table', 'stock_locations'), ('table', 'stock_movements'), ('table', 'stock_receipt_allocations'),
('table', 'stock_reorder_points'), ('table', 'stock_transfers'), ('table', 'supplier_bank_revisions'),
('table', 'supplier_contact_roles'), ('table', 'supplier_contacts'), ('table', 'supplier_item_mappings'),
('table', 'supplier_review_candidates'), ('table', 'suppliers'), ('table', 'take_on_batches'),
('table', 'take_on_rows'), ('table', 'tax_exemption_certificates'), ('table', 'till_categories'),
('table', 'till_layouts'), ('table', 'unit_conversions'), ('table', 'validation_policies'),
('table', 'vat_declarations'), ('table', 'vat_filing_profiles'), ('table', 'vat_rates'),
('table', 'workspace_documents'), ('table', 'workspace_field_definitions'), ('table', 'workspace_field_values'),
('table', 'workspace_role_members'), ('table', 'workspace_roles'), ('table', 'workspace_template_applications'),
('table', 'workspace_units'), ('table', 'workspaces'),
('function', 'absence_kind_v1'), ('function', 'absence_sessions_v1'), ('function', 'absences_v1'),
('function', 'account_group_details'), ('function', 'account_group_members_of'),
('function', 'account_group_message_reach'), ('function', 'accounting_source_snapshot_v1'),
('function', 'accounting_transfers_v1'), ('function', 'asset_candidate_lines_v1'),
('function', 'asset_valuations_page_v1'), ('function', 'bank_import_names_unattached_v1'),
('function', 'bank_line_last_time_v1'), ('function', 'bank_statement_lines_v1'), ('function', 'bank_statements_v1'),
('function', 'bi_query_batch_v1'), ('function', 'bi_views_list'), ('function', 'billing_customers_v1'),
('function', 'billing_party_links_asked_v1'), ('function', 'billing_party_links_v1'),
('function', 'billing_run_overview_v1'), ('function', 'book_chart'), ('function', 'book_periods_v1'),
('function', 'book_profiles'), ('function', 'booking_prices'), ('function', 'business_access_ended_v1'),
('function', 'business_card_v1'), ('function', 'business_payables_page_v1'),
('function', 'business_receivables_page_v1'), ('function', 'business_receivables_summary_v1'),
('function', 'calendar_items'), ('function', 'capability_states_v1'), ('function', 'charge_codes_v1'),
('function', 'charges_without_bill_v1'), ('function', 'class_buy_offer_v1'), ('function', 'class_feed_v1'),
('function', 'class_passes_v1'), ('function', 'class_places_ahead_v1'),
('function', 'client_record_disposal_preview_v1'), ('function', 'client_record_holds_v1'),
('function', 'client_record_policies_v1'), ('function', 'client_record_reads_v1'), ('function', 'compute_postings'),
('function', 'conversation_details'), ('function', 'conversation_whatsapp_group_v1'),
('function', 'cost_allocation_rules_v1'), ('function', 'counter_day_report_v1'),
('function', 'counter_discount_approvers_v1'), ('function', 'counter_dsfinvk_period_v1'),
('function', 'counter_goods_short_v1'), ('function', 'counter_hanging_receipts_v1'),
('function', 'counter_item_lots_v1'), ('function', 'counter_journal_archive_v1'),
('function', 'counter_offline_list_v1'), ('function', 'counter_readiness_v1'),
('function', 'counter_second_person_approvers_v1'), ('function', 'counter_selling_places_v1'),
('function', 'counter_session_expected_v1'), ('function', 'counter_till_stock_v1'), ('function', 'counterparts_v1'),
('function', 'credit_note_goods_v1'), ('function', 'current_privacy_notice'), ('function', 'customer_addresses_v1'),
('function', 'customer_contacts_v1'), ('function', 'customer_groups_v1'),
('function', 'customer_item_code_resolve_v1'), ('function', 'customer_item_codes_v1'),
('function', 'customer_order_history_v1'), ('function', 'customer_order_rest_preview_v1'),
('function', 'customer_order_v1'), ('function', 'customer_orders_v1'), ('function', 'customer_quote_v1'),
('function', 'customer_quotes_v1'), ('function', 'customer_statement_period_v1'),
('function', 'customer_statement_v1'), ('function', 'customer_vat_numbers_v1'), ('function', 'decision_waits_v1'),
('function', 'deskilo_app_floor'), ('function', 'deskilo_schema_version'), ('function', 'einvoice_delivery_file_v1'),
('function', 'einvoice_inbox_file_v1'), ('function', 'einvoice_match_candidates'),
('function', 'einvoice_originals_v1'), ('function', 'employment_terms_v1'),
('function', 'export_workspace_configuration'), ('function', 'export_workspace_records'),
('function', 'feature_choices_v1'), ('function', 'feature_records_v1'), ('function', 'financial_command_outcome_v1'),
('function', 'former_member_customer_facts_v1'), ('function', 'get_setup_journey'),
('function', 'get_setup_step_draft'), ('function', 'goods_abroad_facts_v1'),
('function', 'goods_deliveries_back_v1'), ('function', 'goods_delivery_facts_v1'),
('function', 'goods_proofs_missing_v1'), ('function', 'goods_with_customer_v1'), ('function', 'has_badge_pin'),
('function', 'inquiry_messages'), ('function', 'installation_features_v1'), ('function', 'invoice_email_state_v1'),
('function', 'invoice_goods_home_vat_v1'), ('function', 'invoice_goods_proofs_v1'),
('function', 'invoice_link_deliveries_v1'), ('function', 'invoice_reminder_evidence'),
('function', 'invoice_send_basis'), ('function', 'invoice_sent_document'),
('function', 'invoices_from_foreign_sites_v1'), ('function', 'is_platform_owner'),
('function', 'item_compositions_v1'), ('function', 'item_effective_settings_v1'), ('function', 'item_example_v1'),
('function', 'item_group_history_v1'), ('function', 'item_groups_v1'), ('function', 'item_rates_in_force_v1'),
('function', 'kpi_appointments_ahead'), ('function', 'kpi_bank_movements'), ('function', 'kpi_class_places'),
('function', 'kpi_cost_allocation'), ('function', 'kpi_cost_allocation_lines'), ('function', 'kpi_costs_summary'),
('function', 'kpi_counter_today'), ('function', 'kpi_customer_quality'), ('function', 'kpi_finance_summary'),
('function', 'kpi_item_margins'), ('function', 'kpi_memberships_current'), ('function', 'kpi_open_payables'),
('function', 'kpi_open_quotes'), ('function', 'kpi_open_receivables'), ('function', 'kpi_overdue_receivables'),
('function', 'kpi_passes_ending'), ('function', 'kpi_pending_actions_current'), ('function', 'kpi_project_hours'),
('function', 'kpi_project_margin'), ('function', 'kpi_purchases_summary'), ('function', 'kpi_sales_quality'),
('function', 'kpi_seat_capacity'), ('function', 'kpi_session_rows_v1'), ('function', 'kpi_session_sale_rows_v1'),
('function', 'kpi_session_sales'), ('function', 'kpi_sessions'), ('function', 'kpi_stock_below_minimum'),
('function', 'kpi_vendor_quality'), ('function', 'lease_places_use_v1'), ('function', 'lease_rent_spread_v1'),
('function', 'level_sites_v1'), ('function', 'linked_rentals_v1'), ('function', 'me_calendar_v1'),
('function', 'me_meeting_invitable_v1'), ('function', 'me_meeting_v1'), ('function', 'member_account'),
('function', 'member_charge_month_v1'), ('function', 'member_credit_balance'), ('function', 'member_emails'),
('function', 'member_profiles'), ('function', 'member_reimbursements_summary_v1'), ('function', 'member_statement'),
('function', 'message_history'), ('function', 'message_info'), ('function', 'message_marks_in'),
('function', 'min_age_in_force'), ('function', 'my_account_conversation_with'),
('function', 'my_account_conversations'), ('function', 'my_account_group_messages'),
('function', 'my_account_inbox_v1'), ('function', 'my_account_messages'), ('function', 'my_blocks'),
('function', 'my_business_capacities_v1'), ('function', 'my_business_kinds_v1'),
('function', 'my_businesses_summary_v1'), ('function', 'my_contact_availability'),
('function', 'my_conversation_flags'), ('function', 'my_conversations'), ('function', 'my_favorites'),
('function', 'my_finance_overview_v2'), ('function', 'my_financial_activity'),
('function', 'my_financial_activity_v2'), ('function', 'my_group_inbox'), ('function', 'my_guest_participations'),
('function', 'my_inbox'), ('function', 'my_inquiries'), ('function', 'my_joined_records_v1'),
('function', 'my_me_functions_v1'), ('function', 'my_message_requests'), ('function', 'my_organisation_houses_v1'),
('function', 'my_organisations_v1'), ('function', 'my_personal_message_directory_v1'),
('function', 'my_personal_preferences'), ('function', 'my_public_profile'), ('function', 'my_reachable_people'),
('function', 'my_reservations_page_v1'), ('function', 'my_sessions_page_v1'), ('function', 'my_settings'),
('function', 'my_starred_messages'), ('function', 'my_visibility'), ('function', 'my_visibility_network_v1'),
('function', 'my_waiting_v1'), ('function', 'my_whatsapp_groups_v1'), ('function', 'my_whatsapp_shares_v1'),
('function', 'my_workspace_hosts_v1'), ('function', 'my_workspace_inbox_v1'),
('function', 'my_workspace_public_page'), ('function', 'order_backlog_v1'),
('function', 'order_contact_suggestions_v1'), ('function', 'order_line_price_v1'),
('function', 'order_payments_left_out_v1'), ('function', 'order_supply_v1'),
('function', 'organisation_overview_v1'), ('function', 'own_money_account_v1'), ('function', 'party_link_hours_v1'),
('function', 'party_links_asked_v1'), ('function', 'party_links_v1'), ('function', 'passes_ending_v1'),
('function', 'payment_adjustments_v1'), ('function', 'payment_invoice_capacity_v1'),
('function', 'payment_term_profile'), ('function', 'period_check_v1'), ('function', 'place_class_spans'),
('function', 'place_feedback_of'), ('function', 'plan_media_orphans'), ('function', 'posting_parties'),
('function', 'premises_leases_v1'), ('function', 'preview_document_number'), ('function', 'preview_invoice'),
('function', 'preview_invoices_v1'), ('function', 'price_rule_quote'), ('function', 'project_work_v1'),
('function', 'provider_fee_kinds_v1'), ('function', 'public_holidays'), ('function', 'purchase_approval_detail_v1'),
('function', 'purchase_approval_page_v1'), ('function', 'purchase_bank_lines_v1'),
('function', 'purchase_commitment_page_v1'), ('function', 'purchase_decision_state_v1'),
('function', 'purchase_detail_v1'), ('function', 'purchase_payables_page_v1'),
('function', 'purchase_payables_page_v2'), ('function', 'reminder_email_target_v1'),
('function', 'reminder_email_targets_v1'), ('function', 'remote_orders_v1'),
('function', 'rental_charges_invoiced_v1'), ('function', 'rental_charges_open_v1'),
('function', 'reservation_request_outcome'), ('function', 'retention_holds'), ('function', 'role_rights_i_may_give'),
('function', 'room_booked_spans'), ('function', 'room_offer_v1'), ('function', 'room_rentals_v1'),
('function', 'sales_contribution_v1'), ('function', 'sales_policies_v1'), ('function', 'sales_tax_return'),
('function', 'same_person_v1'), ('function', 'sample_data_status'), ('function', 'service_fulfilment_of_line_v1'),
('function', 'service_fulfilment_v1'), ('function', 'service_fulfilments_v1'),
('function', 'session_book_for_client_options_v1'), ('function', 'session_book_for_client_options_v2'),
('function', 'session_business_cancel_offer_v1'), ('function', 'session_class_prices_v1'),
('function', 'session_client_place_v1'), ('function', 'session_clients_v1'), ('function', 'session_courses_v1'),
('function', 'session_deposit_reconciliations_v1'), ('function', 'session_desk_customers_v1'),
('function', 'session_engagement_open_v1'), ('function', 'session_entry_leaders_v1'),
('function', 'session_fee_my_statements_v1'), ('function', 'session_fee_rules_v1'),
('function', 'session_fee_statements_v1'), ('function', 'session_free_times_v1'),
('function', 'session_join_requests_v1'), ('function', 'session_my_day_v1'), ('function', 'session_note_v1'),
('function', 'session_notice_choices_v1'), ('function', 'session_open_places_v1'), ('function', 'session_places_v1'),
('function', 'session_practitioner_engagements_v1'), ('function', 'session_request_outcome'),
('function', 'session_room_hire_quote_v1'), ('function', 'session_room_hire_v1'),
('function', 'session_room_place_clashes_v1'), ('function', 'session_room_reservations_v1'),
('function', 'session_room_reserve_check_v1'), ('function', 'session_room_reserve_options_v1'),
('function', 'session_roster_v1'), ('function', 'session_teachers_v1'), ('function', 'session_weeks_ahead'),
('function', 'session_withdrawals_v1'), ('function', 'setting_history'), ('function', 'shared_workspaces_of_group'),
('function', 'shared_workspaces_with'), ('function', 'site_figures_v1'), ('function', 'small_business_turnover_v1'),
('function', 'sold_by_weight_in_force'), ('function', 'space_host_roster'),
('function', 'space_rental_series_preview_v1'), ('function', 'stock_count_history_v1'),
('function', 'stock_count_task_v1'), ('function', 'stock_count_tasks_v1'), ('function', 'stock_counts_v1'),
('function', 'stock_document_goods_v1'), ('function', 'stock_expiry_report_v1'),
('function', 'stock_fefo_proposal_v1'), ('function', 'stock_goods_trace_v1'), ('function', 'stock_hu_lot_trace_v1'),
('function', 'stock_hu_page_v1'), ('function', 'stock_hu_v1'), ('function', 'stock_label_items_v1'),
('function', 'stock_low_v1'), ('function', 'stock_movements_page_v1'), ('function', 'stock_never_moved_v1'),
('function', 'stock_on_hand_page_v1'), ('function', 'stock_places_standing_v1'),
('function', 'stock_registry_page_v1'), ('function', 'stock_replenishment_v1'),
('function', 'stock_resolve_code_v1'), ('function', 'stock_resolve_codes_v1'), ('function', 'stock_reversible_v1'),
('function', 'stock_tags_v1'), ('function', 'stock_trace_chain_v1'), ('function', 'stock_trace_find_v1'),
('function', 'stock_valuation_v1'), ('function', 'stock_where_is_v1'), ('function', 'stopped_outside_v1'),
('function', 'stuck_decisions_v1'), ('function', 'supplier_balances_v1'), ('function', 'supplier_credits_v1'),
('function', 'supplier_item_terms_v1'), ('function', 'supplier_party_members_v1'),
('function', 'supplier_payables_page_v1'), ('function', 'take_on_lines_v1'), ('function', 'take_on_remarked_v1'),
('function', 'tax_reference'), ('function', 'tax_reference_history'), ('function', 'till_bills_waiting_v1'),
('function', 'till_category_in_force'), ('function', 'till_in_returns_v1'), ('function', 'till_receipts_issued_v1'),
('function', 'till_report_months_v1'), ('function', 'till_sale_years_v1'), ('function', 'till_sales_left_out_v1'),
('function', 'till_sales_not_in_books_v1'), ('function', 'till_sales_not_in_documents_v1'),
('function', 'till_sales_not_in_returns_v1'), ('function', 'till_vat_days_v1'), ('function', 'unchosen_plans_v1'),
('function', 'usage_records_read_v1'), ('function', 'use_catalogue_balance_v1'),
('function', 'vat_input_left_out_v1'), ('function', 'verify_invoice_signature'), ('function', 'vies_check_subject'),
('function', 'whatsapp_group_open_v1'), ('function', 'whatsapp_groups_take_out_v1'),
('function', 'whatsapp_groups_v1'), ('function', 'whatsapp_handover_v1'), ('function', 'who_can_access_me'),
('function', 'work_hours_provenance'), ('function', 'workspace_assets_v1'), ('function', 'workspace_clock_days_v1'),
('function', 'workspace_clock_v1'), ('function', 'workspace_feedback_of'), ('function', 'workspace_inquiries'),
('function', 'workspace_local_readiness'), ('function', 'workspace_readiness'),
('function', 'workspace_recorded_payments_v1'), ('function', 'workspace_setup_status'),
('function', 'workspace_status'), ('function', 'workspace_waiting_v1');
-- END LOOK READINGS

-- the mark is written while the business rests
select pg_temp.look_patch('public.tables_open_at_rest()', array[
  [$a$('businesses_at_rest', 'says who is at rest'),$a$,
   $a$('businesses_at_rest', 'says who is at rest'),
         ('shown_businesses', 'says who is at rest and shown'),$a$]]);
select public.ensure_rest_guards('shown_businesses');

alter table public.businesses_at_rest drop constraint businesses_at_rest_reason_check;
alter table public.businesses_at_rest add constraint businesses_at_rest_reason_check
  check (reason in ('moving_away', 'arrived', 'other', 'moved_away', 'shown'));

-- none of these is a record of a business: a business that moved away leaves nothing in them
select pg_temp.look_patch('public.business_records_judged()', array[
  [$a$'licence_plans', 'maintenance_runs'$a$, $a$'licence_plans', 'look_days', 'look_readings', 'look_scenarios', 'look_visits', 'maintenance_runs'$a$]]);

-- ── 2. what a visitor's call is ─────────────────────────────────────────────────────────────────────────────────────
-- The mark look_begin puts into the claims of the call. A token that came over the network cannot carry it: look_begin refuses one
-- with a person in it, and the sign-in writes no such claim.
create function public.look_call()
returns boolean language sql stable set search_path = public as $fn$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb ? 'look'
$fn$;
revoke execute on function public.look_call() from public;
grant execute on function public.look_call() to anon, authenticated;
comment on function public.look_call() is 'Whether this call is that of a visitor of a shown business.';

-- Whether the person [p_user] runs this server or a part of it.
create function public.look_runs_the_server(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.platform_admins a where a.user_id = p_user)
      or exists (select 1 from public.instance_delegates d where d.user_id = p_user and d.status = 'active')
$fn$;
revoke execute on function public.look_runs_the_server(uuid) from public, anon, authenticated;
comment on function public.look_runs_the_server(uuid) is 'Whether a person runs this server: such a person lends their sight to no visitor.';

-- Whether visitors may see the business [p_workspace_id] now: it is shown, and so is every business its records or the made-up people lead
-- to. One that is taken away closes, at the same moment, those that name it.
create function public.look_open(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  with recursive reached(id) as (
    select p_workspace_id
    union
    select n.id from reached r
      join public.shown_businesses s on s.workspace_id = r.id
     cross join lateral (select unnest(s.related) union all
                         select m.workspace_id from public.members m where m.user_id in (s.owner_user, s.member_user)) n(id))
  select not exists (select 1 from reached r where not exists (select 1 from public.shown_businesses s where s.workspace_id = r.id))
     and not exists (select 1 from reached r join public.shown_businesses s on s.workspace_id = r.id
                      where public.look_runs_the_server(s.owner_user) or public.look_runs_the_server(s.member_user))
$fn$;
revoke execute on function public.look_open(uuid) from public, anon, authenticated;
comment on function public.look_open(uuid) is
  'Whether visitors see this business now: it and every business it leads to are shown, and none of the people who lend their sight runs the server.';

-- The people a visitor may see: those of the open shown businesses. Read by the policy of the profiles.
create function public.look_people()
returns setof uuid language sql stable security definer set search_path = public as $fn$
  select distinct m.user_id from public.shown_businesses s join public.members m on m.workspace_id = s.workspace_id
   where auth.uid() is not null and public.look_call() and public.look_open(s.workspace_id) and m.user_id is not null
$fn$;
revoke execute on function public.look_people() from public, anon;
grant execute on function public.look_people() to authenticated;
comment on function public.look_people() is 'For a visitor''s call: the people of the shown businesses. For anybody else: nobody.';

-- Answers the header of a visitor: {"claims": ..., "writes": ...} or {"no": reason, "status": ..., "wait": seconds}.
create function public.look_answer(p_look text, p_method text, p_path text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  c_slots constant integer := 5760;  -- the advisory locks of the calls of all visitors
  c_visit constant integer := 5761;  -- and of one visit
  c_each constant integer := 3;      -- the calls one visit may have under way
  v_room integer := (public.setting_value(null, 'instance.look_calls_at_once') #>> '{}')::integer;
  v_business uuid;
  v_sight text;
  v_visit uuid;
  v_person uuid;
  v_got boolean := false;
begin
  if auth.uid() is not null or public.mcp_is_delegated() then
    return '{"no": "signed_in", "status": 403}';
  end if;
  if p_look <> 'door' then
    if p_look !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/(owner|member)/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
      return '{"no": "malformed", "status": 400}';
    end if;
    v_business := split_part(p_look, '/', 1)::uuid;
    v_sight := split_part(p_look, '/', 2);
    v_visit := split_part(p_look, '/', 3)::uuid;
    -- real time: a visit lasts as long as the clock on the wall says, whatever date the business stands on
    if not exists (select 1 from public.look_visits v where v.id = v_visit and v.ends_at > now()) then -- real time: the end of a visit
      return '{"no": "visit_over", "status": 401}';
    end if;
  end if;
  -- what may be asked: at the door the two calls of the door, inside what the list names
  if p_look = 'door' then
    if p_method <> 'POST' or p_path not in ('/rpc/look_scenarios_v1', '/rpc/look_enter_v1') then
      return '{"no": "not_listed", "status": 403}';
    end if;
  elsif not (case when p_path like '/rpc/%' then p_method in ('GET', 'POST') else p_method in ('GET', 'HEAD') end)
     or not exists (select 1 from public.look_readings r
                     where (r.kind = 'function' and '/rpc/' || r.name = p_path) or (r.kind = 'table' and '/' || r.name = p_path)) then
    return jsonb_build_object('no', 'not_listed', 'status', 403);
  end if;
  if p_look <> 'door' then
    select case v_sight when 'owner' then s.owner_user else s.member_user end into v_person
      from public.shown_businesses s where s.workspace_id = v_business;
    if v_person is null or not public.look_open(v_business) then
      return '{"no": "not_shown", "status": 403}';
    end if;
  end if;
  -- a free place, first of the visit and then of all visitors; the lock goes with the transaction
  for i in 1 .. case when p_look = 'door' then 0 else c_each end loop
    v_got := pg_try_advisory_xact_lock(c_visit, hashtext(v_visit::text || i));
    exit when v_got;
  end loop;
  if v_got or p_look = 'door' then
    v_got := false;
    for i in 1 .. v_room loop
      v_got := pg_try_advisory_xact_lock(c_slots, i);
      exit when v_got;
    end loop;
  end if;
  if not v_got then
    return '{"no": "busy", "status": 429, "wait": 1}';
  end if;
  return jsonb_build_object(
    'claims', jsonb_strip_nulls(jsonb_build_object('sub', v_person, 'role', 'authenticated', 'aal', case when v_person is not null then 'aal1' end,
                                                   'look', coalesce(v_business::text, 'door'))),
    'writes', p_look = 'door' and p_path = '/rpc/look_enter_v1');
end
$fn$;
revoke execute on function public.look_answer(text, text, text) from public, anon;
grant execute on function public.look_answer(text, text, text) to authenticated;
comment on function public.look_answer(text, text, text) is
  'Before a visitor''s call: whether it may run, and as whom. A person who is signed in is always refused.';

-- Runs before a call that carries the header x-deskilo-look. Afterwards the call is that of the made-up person and can only read, or it
-- has been refused. It works with the rights of the caller, because only the session itself may change its role.
create function public.look_begin(p_look text, p_method text, p_path text)
returns void language plpgsql set search_path = public as $fn$
declare
  v_claims jsonb := coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
  v jsonb := '{"no": "signed_in", "status": 403}';
begin
  -- a signed-in person, an assistant and the server itself never look around with somebody else's eyes
  if v_claims ->> 'sub' is null and coalesce(v_claims ->> 'role', 'anon') = 'anon' and not v_claims ? 'client_id' then
    perform set_config('role', 'authenticated', true);
    v := public.look_answer(p_look, p_method, p_path);
  end if;
  if v ? 'no' then
    raise sqlstate 'PGRST' using
      message = json_build_object('code', 'DKR38', 'message', 'a visitor of the examples may not do this: ' || (v ->> 'no'),
                                  'details', json_build_object('reason', v ->> 'no')::text)::text,
      detail = json_build_object('status', (v ->> 'status')::integer, 'headers',
                                 case when v ? 'wait' then json_build_object('Retry-After', v ->> 'wait') else json_build_object() end)::text;
  end if;
  perform set_config('request.jwt.claims', (v -> 'claims')::text, true);
  perform set_config('statement_timeout', '5s', true);
  if not (v ->> 'writes')::boolean then
    perform set_config('transaction_read_only', 'on', true);
  end if;
end
$fn$;
revoke execute on function public.look_begin(text, text, text) from public;
grant execute on function public.look_begin(text, text, text) to anon, authenticated;
comment on function public.look_begin(text, text, text) is
  'Called by mcp_pre_request for the header x-deskilo-look: makes the call that of a made-up person who can only read, or refuses it.';

select pg_temp.look_patch('public.mcp_pre_request()', array[
  [$a$  v_clock text;
$a$, $a$  v_clock text;
  v_look text := nullif(current_setting('request.headers', true), '')::json ->> 'x-deskilo-look';
$a$],
  [$a$begin
$a$, $a$begin
  -- a visitor of a shown business: from here on the call can only read, or it is refused
  if v_look is not null then
    perform public.look_begin(v_look, v_method, v_path);
    return;
  end if;
$a$]]);

-- the settings of the server itself are not for visitors
select pg_temp.look_patch('public.my_settings(uuid)', array[
  [$a$from public.setting_definitions d), '[]'::jsonb);$a$,
   $a$from public.setting_definitions d where not (public.look_call() and d.key like 'instance.%')), '[]'::jsonb);$a$]]);

-- the calendar of somebody else notes who read it; a visitor is nobody, and their call could not write the note
select pg_temp.look_patch('public.calendar_items(uuid, timestamptz, timestamptz, text[], uuid)', array[
  [$a$      if not v_self then
        insert into public.data_access_log$a$, $a$      if not v_self and not public.look_call() then
        insert into public.data_access_log$a$]]);

-- ── 3. what nobody sees while looking around ────────────────────────────────────────────────────────────────────────
create policy look_withheld on public.accounting_connections as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.member_badges as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.push_endpoints as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.invitations as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.billing_party_link_codes as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.counter_tse_connections as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.national_channel_authorisations as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.purchase_order_mail_settings as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.billing_access_grants as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.command_request as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_withheld on public.workspace_templates as restrictive for all to authenticated
  using (not public.look_call()) with check (not public.look_call());
create policy look_people_only on public.profiles as restrictive for select to authenticated
  using (not (select public.look_call()) or id in (select public.look_people()));

-- ── 4. the door ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- The scenarios with what may be looked at: what the public page shows before anybody goes in.
create function public.look_scenarios_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null and not public.look_call() then
    perform public.refuse('DKN01', null, 'the examples are read through the door for visitors');
  end if;
  return jsonb_build_object(
    'in_search_engines', public.setting_value(null, 'instance.look_in_search_engines'),
    'visit_minutes', public.setting_value(null, 'instance.look_visit_minutes'),
    'scenarios', coalesce((
      select jsonb_agg((s.file - 'businesses' - 'format' - 'version') || jsonb_build_object('businesses', b.list) order by s.file ->> 'first_day' desc, s.key)
        from public.look_scenarios s
       cross join lateral (
         select jsonb_agg(jsonb_build_object('id', w.id, 'name', w.name, 'about', e.entry -> 'about',
                                             'sights', jsonb_strip_nulls(jsonb_build_object('owner', x.owner_user, 'member', x.member_user)),
                                             'today', public.workspace_today(w.id)) order by e.place) as list
           from public.shown_businesses x join public.workspaces w on w.id = x.workspace_id
           join lateral jsonb_array_elements(s.file -> 'businesses') with ordinality e(entry, place) on e.entry ->> 'name' = w.name
          where x.scenario_key = s.key and public.look_open(x.workspace_id)) b
       where b.list is not null), '[]'::jsonb));
end
$fn$;
revoke execute on function public.look_scenarios_v1() from public, anon;
grant execute on function public.look_scenarios_v1() to authenticated;
comment on function public.look_scenarios_v1() is 'The scenarios of this server with the businesses visitors may look at, for the public page.';

-- The address of the caller as the installation reads it (caller_address_header), or unknown.
create function public.look_caller()
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_source text := (select i.caller_address_header from public.installation_identity i);
  v_headers jsonb := coalesce(nullif(current_setting('request.headers', true), '')::jsonb, '{}'::jsonb);
  v_address text := case v_source
    when 'cf-connecting-ip' then nullif(btrim(v_headers ->> 'cf-connecting-ip'), '')
    when 'x-forwarded-for' then nullif(btrim(regexp_replace(coalesce(v_headers ->> 'x-forwarded-for', ''), '^.*,', '')), '') end;
begin
  -- an IPv6 caller is its /64, the block one subscriber holds
  return coalesce(case when family(v_address::inet) = 6 then network(set_masklen(v_address::inet, 64))::text else host(v_address::inet) end, 'unknown');
exception when invalid_text_representation then
  return 'unknown';
end
$fn$;
revoke execute on function public.look_caller() from public, anon, authenticated;
comment on function public.look_caller() is 'The address a visitor comes from, for the limit of visits; never kept as it is.';

-- Begins a visit: a number that every further call carries, good for the minutes of the setting. Counted for the address and for the day.
create function public.look_enter_v1()
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_now timestamptz := now(); -- real time: visits are counted by the day of the server
  v_today date := (v_now at time zone 'UTC')::date;
  v_each integer := (public.setting_value(null, 'instance.look_visits_per_visitor') #>> '{}')::integer;
  v_all integer := (public.setting_value(null, 'instance.look_visits_per_day') #>> '{}')::integer;
  v_minutes integer := (public.setting_value(null, 'instance.look_visit_minutes') #>> '{}')::integer;
  v_day public.look_days;
  v_caller text;
  v_mine integer;
  v_id uuid;
begin
  if auth.uid() is not null or not public.look_call() then
    perform public.refuse('DKN01', null, 'only a visitor without an account begins a visit');
  end if;
  -- one after the other: the row of the day is held until the end
  insert into public.look_days as d (day) values (v_today) on conflict (day) do update set visits = d.visits returning * into v_day;
  update public.look_days set salt = null where day < v_today and salt is not null;
  delete from public.look_visits where day < v_today and ends_at < v_now;
  v_caller := md5(v_day.salt::text || '|' || public.look_caller());
  select count(*) into v_mine from public.look_visits v where v.day = v_today and v.caller = v_caller;
  if v_day.visits >= v_all or v_mine >= v_each then
    perform public.refuse('DKR38', jsonb_build_object('reason', case when v_mine >= v_each then 'visits_used' else 'day_full' end),
                          'no more visits today: come back tomorrow');
  end if;
  insert into public.look_visits (day, caller, ends_at) values (v_today, v_caller, v_now + make_interval(mins => v_minutes)) returning id into v_id;
  update public.look_days set visits = visits + 1, visitors = visitors + case when v_mine = 0 then 1 else 0 end where day = v_today;
  return jsonb_build_object('visit', v_id, 'ends_at', v_now + make_interval(mins => v_minutes));
end
$fn$;
revoke execute on function public.look_enter_v1() from public, anon;
grant execute on function public.look_enter_v1() to authenticated;
comment on function public.look_enter_v1() is 'A visitor without an account begins a visit of the shown businesses; refused with DKR38 when the visits of the day are used up.';

-- ── 5. the operator ─────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_address] ends in a name that is reserved for examples (RFC 2606, RFC 6761), so that nobody receives mail there.
create function public.look_made_up_address(p_address text)
returns boolean language sql immutable set search_path = public as $fn$
  select lower(p_address) ~ '(@|\.)(example\.(com|net|org)|[a-z0-9-]+\.(example|test|invalid|localhost))$'
      or lower(p_address) ~ '@(example|test|invalid|localhost)$'
$fn$;
revoke execute on function public.look_made_up_address(text) from public, anon, authenticated;
comment on function public.look_made_up_address(text) is 'Whether a mail address is made up: its domain is one that is reserved for examples and never given to anybody.';

-- Where a business holds an address that may be a real person's: each table with the number of its rows, never the address itself.
-- Every table of the business is read, and those whose rows hang on one of its rows, so a new table is looked at without anybody
-- writing it down here.
create function public.look_real_addresses(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  c_address constant text := '[a-z0-9._%+''-]+@[a-z0-9-]+(?:\.[a-z0-9-]+)+';
  c_holds constant text := 'select count(*) from public.%I t where %s and position(''@'' in to_jsonb(t)::text) > 0 and exists ('
    'select 1 from regexp_matches(to_jsonb(t)::text, $2, ''gi'') m where not public.look_made_up_address(m[1]))';
  v_where text;
  v_count bigint;
  v_out jsonb := '[]';
  r record;
begin
  for r in select c.relname::text as name,
                  exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped) as own,
                  (select string_agg(format('exists (select 1 from %s p where p.%I = t.%I and p.workspace_id = $1)', k.confrelid::regclass, f.attname, a.attname), ' or ')
                     from pg_constraint k
                     join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
                     join pg_attribute f on f.attrelid = k.confrelid and f.attnum = k.confkey[1]
                     join pg_attribute w on w.attrelid = k.confrelid and w.attname = 'workspace_id' and not w.attisdropped
                    where k.conrelid = c.oid and k.contype = 'f' and array_length(k.conkey, 1) = 1) as parent
             from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname <> 'workspaces'
            order by c.relname loop
    v_where := case when r.own then 't.workspace_id = $1' else '(' || r.parent || ')' end;
    continue when v_where is null;
    execute format(c_holds, r.name, v_where) into v_count using p_workspace_id, '(' || c_address || ')';
    if v_count > 0 then v_out := v_out || jsonb_build_object('table', r.name, 'count', v_count); end if;
  end loop;
  execute format(c_holds, 'workspaces', 't.id = $1') into v_count using p_workspace_id, '(' || c_address || ')';
  if v_count > 0 then v_out := v_out || jsonb_build_object('table', 'workspaces', 'count', v_count); end if;
  execute format(c_holds, 'profiles', 't.id in (select m.user_id from public.members m where m.workspace_id = $1)') into v_count
    using p_workspace_id, '(' || c_address || ')';
  if v_count > 0 then v_out := v_out || jsonb_build_object('table', 'profiles', 'count', v_count); end if;
  select count(*) into v_count from public.members m join auth.users u on u.id = m.user_id
   where m.workspace_id = p_workspace_id and coalesce(u.email, '') <> '' and not public.look_made_up_address(u.email);
  if v_count > 0 then v_out := v_out || jsonb_build_object('table', 'sign_in', 'count', v_count); end if;
  return v_out;
end
$fn$;
revoke execute on function public.look_real_addresses(uuid) from public, anon, authenticated;
comment on function public.look_real_addresses(uuid) is
  'The tables in which a business holds a mail address outside the domains for examples, with the number of rows: behind it may stand a real person.';

-- The businesses the records of [p_workspace_id] name, from either side: every column of a table that names a business beside its own.
create function public.look_related(p_workspace_id uuid)
returns uuid[] language plpgsql stable security definer set search_path = public as $fn$
declare
  v_found uuid[];
  v_out uuid[] := '{}';
  r record;
begin
  for r in select c.relname::text as name, array_agg(a.attname::text) as columns
             from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped and a.atttypid = 'uuid'::regtype
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attname ~ '(workspace|business)_id$'
              and c.relname not in ('shown_businesses', 'business_names_kept')
            group by c.relname having count(*) > 1 order by c.relname loop
    execute format('select array_agg(distinct x) from public.%I t cross join lateral unnest(array[%s]) x where $1 in (%s) and x <> $1', r.name,
                   (select string_agg(format('t.%I', q), ', ') from unnest(r.columns) q), (select string_agg(format('t.%I', q), ', ') from unnest(r.columns) q))
      into v_found using p_workspace_id;
    v_out := v_out || coalesce(v_found, '{}');
  end loop;
  -- a supplier or a customer written down by hand under the name of a business of this server names it just as well
  v_out := v_out || array(select w.id from public.workspaces w
                           where w.id <> p_workspace_id and lower(btrim(w.name)) in (
                             select lower(btrim(s.name)) from public.suppliers s where s.workspace_id = p_workspace_id
                             union select lower(btrim(b.company)) from public.billing_parties b where b.workspace_id = p_workspace_id and b.company <> ''));
  return array(select distinct x from unnest(v_out) x join public.workspaces w on w.id = x order by x);
end
$fn$;
revoke execute on function public.look_related(uuid) from public, anon, authenticated;
comment on function public.look_related(uuid) is
  'The other businesses of this server that the records of a business name: orders, bills, hours and links in both directions, and the suppliers and customers who bear such a name.';

-- What is wrong with the file of a scenario, as one word, or null.
create function public.look_scenario_problem(p_file jsonb)
returns text language plpgsql stable set search_path = public as $fn$
declare
  c_languages constant text[] := array['en', 'de', 'fr', 'es', 'it'];
  v_entry jsonb;
  v_first date;
  v_last date;
begin
  if p_file ->> 'format' is distinct from 'deskilo.scenario' or p_file ->> 'version' is distinct from '1' then return 'format'; end if;
  if coalesce(p_file ->> 'key', '') !~ '^[a-z0-9][a-z0-9-]{1,39}$' then return 'key'; end if;
  if not coalesce(public.country_known(p_file ->> 'country', 'postal'), false) then return 'country'; end if;
  if not exists (select 1 from public.currency_reference c where c.code = p_file ->> 'currency') then return 'currency'; end if;
  if not exists (select 1 from pg_timezone_names z where z.name = p_file ->> 'time_zone') then return 'time_zone'; end if;
  if coalesce(p_file ->> 'language', '') !~ '^[a-z]{2}$' then return 'language'; end if;
  begin
    v_first := (p_file ->> 'first_day')::date;
    v_last := (p_file ->> 'last_day')::date;
  exception when data_exception then return 'days';
  end;
  if v_first is null or v_last is null or v_last < v_first then return 'days'; end if;
  if jsonb_typeof(p_file -> 'businesses') is distinct from 'array' or jsonb_array_length(p_file -> 'businesses') not between 1 and 200 then
    return 'businesses';
  end if;
  for v_entry in select jsonb_build_object('name', p_file -> 'name') union all select jsonb_build_object('about', p_file -> 'about')
                 union all select jsonb_build_object('about', b -> 'about') from jsonb_array_elements(p_file -> 'businesses') b loop
    declare
      v_words jsonb := coalesce(v_entry -> 'name', v_entry -> 'about');
    begin
      -- English is there for every language that is missing
      if jsonb_typeof(v_words) is distinct from 'object' or btrim(coalesce(v_words ->> 'en', '')) = ''
         or exists (select 1 from jsonb_each(v_words) w where w.key <> all (c_languages) or jsonb_typeof(w.value) <> 'string'
                                                            or char_length(w.value #>> '{}') > 600) then
        return 'words';
      end if;
    end;
  end loop;
  if (select count(distinct b ->> 'name') filter (where btrim(b ->> 'name') <> '') from jsonb_array_elements(p_file -> 'businesses') b)
     <> jsonb_array_length(p_file -> 'businesses') then return 'business_names'; end if;
  return null;
end
$fn$;
revoke execute on function public.look_scenario_problem(jsonb) from public, anon, authenticated;
comment on function public.look_scenario_problem(jsonb) is
  'What is wrong with the file of a scenario: format, key, country, currency, time_zone, language, days, businesses, business_names or words; null when it is good.';

-- Everything the operator's page shows: the scenarios, what is shown, what could be, and how many came.
create function public.operator_shown_businesses_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(true);
  return jsonb_build_object(
    'scenarios', coalesce((select jsonb_agg(s.file order by s.file ->> 'first_day' desc, s.key) from public.look_scenarios s), '[]'::jsonb),
    'shown', coalesce((
      select jsonb_agg(jsonb_build_object(
               'business_id', w.id, 'name', w.name, 'scenario', s.scenario_key, 'since', s.shown_at, 'open', public.look_open(w.id),
               'owner', coalesce(nullif(public.profile_full_name(po), ''), po.display_name),
               'member', coalesce(nullif(public.profile_full_name(pm), ''), pm.display_name),
               'waits_for', coalesce((select jsonb_agg(distinct o.name) from public.workspaces o
                                       where o.id in (select unnest(s.related) union select m.workspace_id from public.members m where m.user_id in (s.owner_user, s.member_user))
                                         and not exists (select 1 from public.shown_businesses y where y.workspace_id = o.id)), '[]'::jsonb)) order by s.scenario_key, w.name, w.id)
        from public.shown_businesses s join public.workspaces w on w.id = s.workspace_id
        left join public.profiles po on po.id = s.owner_user left join public.profiles pm on pm.id = s.member_user), '[]'::jsonb),
    'could_be', coalesce((
      select jsonb_agg(jsonb_build_object('business_id', w.id, 'name', w.name) order by w.name, w.id)
        from public.businesses_at_rest r join public.workspaces w on w.id = r.workspace_id
       where w.environment = 'dev' and r.reason in ('other', 'moving_away', 'arrived')
         and not exists (select 1 from public.shown_businesses y where y.workspace_id = w.id)), '[]'::jsonb),
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', d.day, 'visitors', d.visitors, 'visits', d.visits) order by d.day desc)
                        from (select * from public.look_days order by day desc limit 31) d), '[]'::jsonb));
end
$fn$;
revoke execute on function public.operator_shown_businesses_v1() from public, anon;
grant execute on function public.operator_shown_businesses_v1() to authenticated;
comment on function public.operator_shown_businesses_v1() is
  'For the operator with the second factor: the scenarios, the businesses shown to visitors and those that could be, and how many visitors came on each of the last days.';

-- Keeps the file of a scenario; the same key again replaces it, and what is shown of it stays shown.
create function public.operator_save_look_scenario_v1(p_file jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_problem text;
begin
  perform public.instance_operator_require(true);
  v_problem := public.look_scenario_problem(p_file);
  if v_problem is null and octet_length(p_file::text) > 200000 then v_problem := 'format'; end if;
  if v_problem is null and exists (
       select 1 from public.shown_businesses s join public.workspaces w on w.id = s.workspace_id
        where s.scenario_key = p_file ->> 'key'
          and not exists (select 1 from jsonb_array_elements(p_file -> 'businesses') b where b ->> 'name' = w.name)) then
    v_problem := 'shown_business_missing';
  end if;
  if v_problem is not null then
    perform public.refuse('DKR37', jsonb_build_object('reason', 'scenario', 'part', v_problem), 'this file is not a scenario: ' || v_problem);
  end if;
  insert into public.look_scenarios as s (key, file, saved_by) values (p_file ->> 'key', p_file, auth.uid())
  on conflict (key) do update set file = excluded.file, saved_at = now(), saved_by = excluded.saved_by; -- real time: when the file was saved
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'look_scenario_saved', 'instance_operator:' || auth.uid(), jsonb_build_object('scenario', p_file ->> 'key'));
  return jsonb_build_object('key', p_file ->> 'key');
end
$fn$;
revoke execute on function public.operator_save_look_scenario_v1(jsonb) from public, anon;
grant execute on function public.operator_save_look_scenario_v1(jsonb) to authenticated;
comment on function public.operator_save_look_scenario_v1(jsonb) is 'For the operator with the second factor: keeps or replaces the file of a scenario. It shows nothing by itself.';

-- Shows one business to visitors. Only a test business at rest, never one with a real person in it, one by one.
create function public.operator_show_business_v1(p_workspace_id uuid, p_scenario text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  w public.workspaces;
  v_rest public.businesses_at_rest;
  v_file jsonb;
  v_owner uuid;
  v_member uuid;
  v_left jsonb;
  v_related uuid[];
begin
  perform public.instance_operator_require(true);
  select * into w from public.workspaces x where x.id = p_workspace_id;
  if w.id is null then
    perform public.refuse('DKR37', '{"reason": "unknown_business"}', 'there is no business with this id on this server');
  end if;
  if exists (select 1 from public.workspaces x where x.id = any (public.business_rest_rooms(p_workspace_id)) and x.environment is distinct from 'dev') then
    perform public.refuse('DKR37', '{"reason": "not_a_test"}', 'only a test business is shown, and one that belongs to no real one');
  end if;
  -- the row is held: nobody wakes it until this is through
  select * into v_rest from public.businesses_at_rest r where r.workspace_id = p_workspace_id for update;
  if v_rest.workspace_id is null or v_rest.reason not in ('other', 'moving_away', 'arrived', 'shown') then
    perform public.refuse('DKR37', '{"reason": "not_at_rest"}', 'only a business at rest is shown: put it to rest first');
  end if;
  select s.file into v_file from public.look_scenarios s where s.key = p_scenario;
  if v_file is null or not exists (select 1 from jsonb_array_elements(v_file -> 'businesses') b where b ->> 'name' = w.name)
     or v_file ->> 'country' <> w.country_code or v_file ->> 'currency' <> w.currency_code then
    perform public.refuse('DKR37', '{"reason": "not_in_scenario"}', 'the scenario names no business with this name, country and currency');
  end if;
  v_left := public.look_real_addresses(p_workspace_id);
  if v_left <> '[]'::jsonb then
    perform public.refuse('DKR37', jsonb_build_object('reason', 'real_person', 'left', v_left),
                          'this business holds addresses that may belong to real people: every one has to end in a domain for examples');
  end if;
  if exists (select 1 from public.remote_business_links l where l.workspace_id = p_workspace_id) then
    perform public.refuse('DKR37', '{"reason": "other_server"}', 'its records name a business on another server, which visitors cannot be shown');
  end if;
  select m.user_id into v_owner from public.members m
   where m.workspace_id = p_workspace_id and m.is_owner and m.status = 'active' and m.user_id is not null order by m.joined_at, m.id limit 1;
  select m.user_id into v_member from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null and not m.is_owner and not m.is_admin and not m.is_kiosk
   order by exists (select 1 from public.workspace_role_members r where r.member_id = m.id), m.joined_at, m.id limit 1;
  if v_owner is null then
    perform public.refuse('DKR37', '{"reason": "nobody_lends"}', 'this business has no owner with an account who could lend their sight');
  end if;
  if public.look_runs_the_server(v_owner) or public.look_runs_the_server(v_member) then
    perform public.refuse('DKR37', '{"reason": "runs_the_server"}', 'somebody who runs the server lends their sight to nobody');
  end if;
  v_related := public.look_related(p_workspace_id);
  insert into public.shown_businesses as s (workspace_id, scenario_key, owner_user, member_user, related, shown_by)
  values (p_workspace_id, p_scenario, v_owner, v_member, v_related, auth.uid())
  on conflict (workspace_id) do update set scenario_key = excluded.scenario_key, owner_user = excluded.owner_user, member_user = excluded.member_user,
    related = excluded.related, shown_by = excluded.shown_by;
  -- a copy from another server keeps its reason: it can be looked at, and nobody wakes it here
  update public.businesses_at_rest set reason = 'shown' where workspace_id = p_workspace_id and reason <> 'arrived';
  -- an owner reads the code of the own business: what visitors read is a code that opens nothing
  perform set_config('deskilo.rest_lets', p_workspace_id::text, true);
  update public.workspaces set invite_code = 'EXAMPLE' || upper(left(md5(id::text), 12)) where id = p_workspace_id;
  perform set_config('deskilo.rest_lets', '', true);
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_shown', 'instance_operator:' || auth.uid(),
          jsonb_build_object('business', p_workspace_id, 'scenario', p_scenario));
  return jsonb_build_object('shown', true, 'open', public.look_open(p_workspace_id));
end
$fn$;
revoke execute on function public.operator_show_business_v1(uuid, text) from public, anon;
grant execute on function public.operator_show_business_v1(uuid, text) to authenticated;
comment on function public.operator_show_business_v1(uuid, text) is
  'For the operator with the second factor: visitors without an account may look at this test business at rest. Refused with DKR37 and the reason.';

-- Takes one business away from visitors, those who are inside too: their next call is refused.
create function public.operator_hide_business_v1(p_workspace_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(true);
  delete from public.shown_businesses where workspace_id = p_workspace_id;
  return jsonb_build_object('shown', false);
end
$fn$;
revoke execute on function public.operator_hide_business_v1(uuid) from public, anon;
grant execute on function public.operator_hide_business_v1(uuid) to authenticated;
comment on function public.operator_hide_business_v1(uuid) is 'For the operator with the second factor: nobody looks at this business any longer, from the next call on. It stays at rest.';

-- However a mark ends, by the operator or with the rest: the code visitors read is replaced, and the book of the server says so.
create function public.shown_business_ends()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_lets text := coalesce(current_setting('deskilo.rest_lets', true), '');
begin
  perform set_config('deskilo.rest_lets', old.workspace_id::text, true);
  update public.workspaces set invite_code = public.gen_invite_code() where id = old.workspace_id;
  perform set_config('deskilo.rest_lets', v_lets, true);
  update public.businesses_at_rest set reason = 'other' where workspace_id = old.workspace_id and reason = 'shown';
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_hidden', 'instance_operator:' || coalesce(auth.uid()::text, ''), jsonb_build_object('business', old.workspace_id));
  return null;
end
$fn$;
revoke execute on function public.shown_business_ends() from public, anon, authenticated;
comment on function public.shown_business_ends() is 'After a business is shown no longer: gives it a new code to join with and writes the end down.';
create trigger shown_businesses_end after delete on public.shown_businesses for each row execute function public.shown_business_ends();

select public.set_deskilo_schema_version(1595);
