-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What belongs to a business when it moves to another server? Every table has a line here, and so has every column of a
-- travelling table whose name or type says it may hold a key. Compared with the catalogue both ways: a new table or column is
-- red until somebody decides, and a line whose table or column is gone goes as well. scripts/business_move.py reads the lists and
-- the question from this file, so what it copies is what stands here.
--
-- The decisions: "travels" is in the copy. "waits" is in the copy too, for a person who first has to confirm on the new server.
-- "anew" stays behind and is connected or signed in again there. "stays" belongs to this server, to a person or to two businesses.
-- A print (hash) of something short counts as the thing itself: it can be guessed back.
-- When in doubt, stays or anew: a row that is missing can be fetched later, a key that travelled cannot be called back.
begin;
select plan(31);

create temp table tables_listed as
select btrim(name) as name, btrim(split_part(line, ' | ', 1)) as decision, btrim(split_part(line, ' | ', 3)) as reason
  from regexp_split_to_table($tables$
travels | workspaces | the business itself, with its settings
travels | command_request, financial_command_receipts, purchase_requests | keeps a repeated call from acting twice
travels | reservation_requests, session_requests | keeps a repeated call from acting twice
travels | client_record_assignments, client_record_consents, client_record_disposals | the records the business keeps of its clients
travels | client_record_exports, client_record_holds, client_record_note_revisions | the records the business keeps of its clients
travels | client_record_reads, client_records | the records the business keeps of its clients
travels | data_access_log, platform_access_log, privacy_data_stores | the proof of who read, asked and keeps what
travels | provenance_envelopes, retention_holds, retention_policies, rights_requests | the proof of who read, asked and keeps what
travels | conversation_whatsapp_groups, conversations, workspace_whatsapp_group_marks | its conversations and the groups it named
travels | workspace_whatsapp_group_roles, workspace_whatsapp_groups | its conversations and the groups it named
travels | workspace_whatsapp_links_replaced | its conversations and the groups it named
travels | remote_business_links | a link to another server, agreed again there; its keys stay
travels | remote_orders | the orders with a business on another server, beside the link they came over
travels | accounting_connections | its deliveries name it; signed in again on the new server
travels | capability_states, configuration_choice_events, configuration_row_origins | its settings and how they came about
travels | deployments, sample_data_batches, sample_data_records, setting_values | its settings and how they came about
travels | setup_step_drafts, setup_step_timings, workspace_recovery_evidence | its settings and how they came about
travels | workspace_setup_journeys, workspace_template_applications | its settings and how they came about
travels | counter_cash_entries, counter_cash_reasons, counter_day_closes | the till and its journal, one chain
travels | counter_discount_approvals, counter_evidence, counter_exemptions | the till and its journal, one chain
travels | counter_fiscal_exports, counter_grand_totals, counter_journal_entries | the till and its journal, one chain
travels | counter_journal_keys, counter_offline_sales, counter_payment_reversals | the till and its journal, one chain
travels | counter_receipt_copies, counter_receipt_lines, counter_receipts, counter_refunds | the till and its journal, one chain
travels | counter_second_person_approvals, counter_tenders, counter_till_sessions | the till and its journal, one chain
travels | counter_tills, counter_tse_clients, counter_tse_outages, counter_tse_reopenings | the till and its journal, one chain
travels | counter_tse_transactions, till_categories, till_layouts, verifactu_records | the till and its journal, one chain
travels | bank_accounts, bank_line_closures, bank_line_customer_payments, bank_line_entries | its bank lines and payments
travels | bank_line_links, bank_line_pairs, bank_line_payment_reversals, bank_line_payments | its bank lines and payments
travels | bank_line_receipts, bank_line_recorded_parts, bank_line_reopenings, bank_line_unlinks, bank_line_unmatches | its bank lines and payments
travels | bank_line_unreconciliations, bank_statement_lines, bank_statements, outgoing_payments | its bank lines and payments
travels | till_deposit_matches, till_bill_payments, till_card_matches | which movement or payment the money of the till went into
travels | counter_goods_short | the goods a paid sale took that somebody still has to count
travels | small_business_till_told | which limits its people have read to be passed only by the till
travels | payment_intents, payment_reconciliation_checks, payment_reconciliation_runs | its bank lines and payments
travels | payment_adjustment_answers, payment_adjustments | what the payment provider paid back or disputed of its payments, and what was said of it
travels | payment_term_profiles, provider_fee_kinds, provider_payouts, provider_settlement_costs | its bank lines and payments
travels | provider_settlement_reviews | its bank lines and payments
travels | accounting_deliveries, accounting_export_profiles, accounting_maps, analytics_history | its books, taxes and filings
travels | bi_cost_allocation_rules, bi_export_evidence, book_accounts, book_exports, book_mappings | its books, taxes and filings
travels | book_periods, book_profiles, document_exchange_rates, einvoice_deliveries, einvoice_inbox | its books, taxes and filings
travels | goods_home_vat_records, goods_proof_records, hmrc_submissions, national_channel_acceptances | its books, taxes and filings
travels | national_channel_authorisations, tax_exemption_certificates, vat_declarations | its books, taxes and filings
travels | vat_filing_profiles, vat_rates, vat_return_entries, workspace_vat_statuses | its books, taxes and filings
travels | billing_parties, billing_refusals, billing_runs, charge_codes, credit_note_refunds | its invoices and what is owed
travels | credit_products, invoice_dunning_holds, invoice_email_sends, invoice_issue_notices | its invoices and what is owed
travels | invoice_line_tracks, invoice_match_history, invoice_match_payments, invoice_matches | its invoices and what is owed
travels | invoice_maturities, invoice_originals, invoice_reminders, invoice_transmission_artifacts | its invoices and what is owed
travels | invoice_transmissions, invoices, ledger_charge_moves, ledger_credit_moves, ledger_entries, number_sequences | its invoices and what is owed
travels | reminder_attempts, reminder_email_sends, reminder_intents, standalone_invoice_drafts | its invoices and what is owed
travels | trade_businesses | its invoices and what is owed
travels | class_listings, class_public_workspaces, service_categories | its classes, services and teachers
travels | service_category_practitioners, service_category_rooms | its classes, services and teachers
travels | service_fulfilment_invoice_links, service_fulfilment_transitions, service_fulfilments | its classes, services and teachers
travels | session_bookings, session_change_sets, session_course_series, session_deposits | its classes, services and teachers
travels | session_enrolments, session_entitlement_freezes, session_entitlement_products | its classes, services and teachers
travels | session_entitlement_uses, session_entitlements, session_entry_leaders | its classes, services and teachers
travels | session_fee_lines, session_fee_rules, session_fee_statements, session_join_requests | its classes, services and teachers
travels | session_leaders, session_notes, session_notice_attempts, session_notice_choices | its classes, services and teachers
travels | session_notice_deliveries, session_notices, session_place_purchases | its classes, services and teachers
travels | session_practitioner_accounts, session_practitioner_billing_customers | its classes, services and teachers
travels | session_practitioner_engagement_hours, session_practitioner_engagement_members | its classes, services and teachers
travels | session_practitioner_engagement_rooms, session_practitioner_engagement_services | its classes, services and teachers
travels | session_practitioner_engagement_suppliers, session_practitioner_engagements | its classes, services and teachers
travels | session_practitioner_hours, session_practitioner_services | its classes, services and teachers
travels | session_practitioner_travel, session_practitioners, session_room_hire_charges | its classes, services and teachers
travels | session_room_hires, session_room_kinds, session_room_reservations, session_rooms | its classes, services and teachers
travels | session_rule_versions, session_sale_allocations, session_settings | its classes, services and teachers
travels | session_subscription_changes, session_subscription_periods, session_subscriptions | its classes, services and teachers
travels | session_teacher_placements, session_timetable_entries, session_timetable_exceptions | its classes, services and teachers
travels | session_withdrawal_notices, session_withdrawal_steps, sessions | its classes, services and teachers
travels | asset_valuation_batches, asset_valuation_rows, goods_again_credited, goods_deliveries | its goods and where they lie
travels | goods_delivery_line_codes, goods_delivery_lines, goods_delivery_movements, item_codes | its goods and where they lie
travels | item_composition_parts, item_compositions, item_dimension_values, item_dimensions | its goods and where they lie
travels | item_group_history, item_groups, item_units, item_variant_values, item_variants, services | its goods and where they lie
travels | stock_balances, stock_count_plans, stock_count_task_lines, stock_count_tasks, stock_counts | its goods and where they lie
travels | stock_handling_unit_lines, stock_handling_unit_pieces, stock_handling_units | its goods and where they lie
travels | stock_locations, stock_lot_vat_changes, stock_lots, stock_movement_handling_units | its goods and where they lie
travels | stock_movement_units, stock_movements, stock_receipt_allocations, stock_reorder_points | its goods and where they lie
travels | stock_repack_lines, stock_repacks, stock_returns, stock_reversals, stock_tagged_units | its goods and where they lie
travels | stock_tags, stock_transfer_lines, stock_transfers, unit_conversions, workspace_assets | its goods and where they lie
travels | workspace_units | its goods and where they lie
travels | expense_categories, expense_occurrences, expense_repartitions, expense_schedules | what it buys, and from whom
travels | purchase_commitment_matches, purchase_documents, purchase_lines, purchase_obligations | what it buys, and from whom
travels | purchase_order_counters, purchase_order_lines, purchase_order_mail_settings | what it buys, and from whom
travels | purchase_order_receipt_lines, purchase_order_receipts, purchase_order_sends, purchase_orders | what it buys, and from whom
travels | purchase_settlement_allocations, purchase_sources, purchase_supplier_credits | what it buys, and from whom
travels | purchase_supplier_refunds, supplier_bank_revisions, supplier_contact_roles | what it buys, and from whom
travels | supplier_contacts, supplier_item_mappings, supplier_review_candidates, suppliers | what it buys, and from whom
travels | customer_addresses, customer_contacts, customer_groups, customer_item_codes | its customers, orders and prices
travels | customer_order_invoicings, customer_order_payments, customer_order_revisions | its customers, orders and prices
travels | customer_order_ship_dates, customer_orders, customer_quote_conversions | its customers, orders and prices
travels | customer_quote_decisions, customer_quote_deposits, customer_quote_revisions | its customers, orders and prices
travels | customer_quotes, customer_vat_numbers, fee_bands, packages, plans, price_negotiations | its customers, orders and prices
travels | price_rule_fallbacks, price_rule_lines, quota_extensions, sales_policy_overrides | its customers, orders and prices
travels | employee_bank_revisions, employment_terms, guest_pass_offers, guest_passes | its members and what they may do
travels | managed_identities, member_absences, member_badges, member_credit_uses, member_credits | its members and what they may do
travels | member_notes, member_period_terms, member_term_changes, members, people_told_apart | its members and what they may do
travels | record_joinings, resource_favorites, resource_ratings, validation_policies | its members and what they may do
travels | workspace_application_messages, workspace_applications, workspace_field_definitions | its members and what they may do
travels | workspace_field_labels, workspace_field_option_labels, workspace_field_options | its members and what they may do
travels | workspace_field_retention_holds, workspace_field_value_options, workspace_field_values | its members and what they may do
travels | workspace_role_members, workspace_roles | its members and what they may do
travels | freelance_projects, project_entries, project_milestone_changes, project_milestones | its projects and their hours
travels | project_task_links, project_tasks | its projects and their hours
travels | accessories, charging_stations, closure_days, desks, lease_places, lease_settlements | its rooms, plans and opening hours
travels | lease_terms, level_sites, levels, offices, opening_hours_history, plan_images | its rooms, plans and opening hours
travels | premises_leases, room_rental_audience, room_rental_fees, room_rentals | its rooms, plans and opening hours
travels | seat_accessories, seat_history, seats, sites, space_inquiries, space_rental_fees | its rooms, plans and opening hours
travels | event_decisions, events, reservation_charges, reservation_origins | its bookings, events and what was taken over
travels | reservation_target_history, reservations, take_on_batches, take_on_rows | its bookings, events and what was taken over
travels | usage_records | its bookings, events and what was taken over
travels | retired_invite_codes, workspace_documents, workspace_public_pages | a document or a page of the business
travels | privacy_notices, trace_timings, workspace_templates | names the business in another column
travels | workspace_clocks, workspace_clock_changes, workspace_clock_days | its chosen date and what was run for it: the mark that it stays a test arrives too
travels | conversation_participants, member_employment, member_public_contact | belongs to a member of the business
travels | member_preference_overrides | belongs to a member of the business
travels | space_inquiry_messages, message_events, message_reactions, message_stars | belongs to a message of the business
waits | account_field_audience_spaces, bi_views, class_guest_keys | belongs to a person who first has to confirm
waits | class_teacher_opt_ins, guest_participations, take_on_row_remarks | belongs to a person who first has to confirm
waits | workspace_favorites, workspace_ratings | belongs to a person who first has to confirm
waits | guest_participation_audit | the history of a visit that waits
anew | payment_credentials, einvoice_credentials, counter_tse_connections | a key, code or device, connected again on the new server
anew | kiosk_devices, till_terminals, till_terminal_codes | a key, code or device, connected again on the new server
anew | till_terminal_leases, invitations, billing_access_grants | a key, code or device, connected again on the new server
anew | billing_party_link_codes, remote_link_handshakes | a key, code or device, connected again on the new server
anew | remote_link_invitations | a key, code or device, connected again on the new server
stays | party_links, party_link_decisions, billing_party_links | a row of two businesses, stays with the one that stays
stays | billing_party_link_decisions, interworkspace_orders, interworkspace_changes | a row of two businesses, stays with the one that stays
stays | interworkspace_deliveries, invoice_link_deliveries | a row of two businesses, stays with the one that stays
stays | organisations, organisation_houses | a group of businesses, see the stops
stays | directory_people | one person across businesses, made again there
stays | mcp_action_confirmations, mcp_connection_scopes, mcp_idempotency, mcp_usage | a queue, a limit or a mark of this server
stays | workspace_mcp_policies, workspace_mcp_policy_revisions, badge_auth_attempts | a queue, a limit or a mark of this server
stays | shown_businesses, look_scenarios, look_days, look_visits, look_readings | what visitors of this server may look at, and how many came
stays | business_inbox, business_outbox, realtime_deletions, public_availability_reads | a queue, a limit or a mark of this server
stays | counter_journal_tries | a queue, a limit or a mark of this server
stays | public_workspace_cards, provider_settlement_polls, payment_reconciliation_state | a queue, a limit or a mark of this server
stays | einvoice_receive_states, workspace_licences, readiness_acknowledgements | a queue, a limit or a mark of this server
stays | push_endpoints | the address of a device that signed in here
stays | business_move_owner_codes, business_move_before | the way of an owner to let somebody in, good for days on this server
travels | business_move_undone | which memberships the owner ended, and why
stays | business_late_payments | what a provider still said here of a business that had left
stays | businesses_at_rest | says who rests on this server; the copy names the state in its manifest
travels | business_moves, record_origins | where its records came from, for good: the next move adds lines
travels | moved_people, moved_people_places, moved_rows_waiting | who its people were, and what still waits for them
stays | account_about, account_badge_pins, account_blocks | belongs to a person or an operator, not to one business
stays | account_contact_settings, account_conversations | belongs to a person or an operator, not to one business
stays | account_field_audience, account_group_members | belongs to a person or an operator, not to one business
stays | account_group_messages, account_groups, account_messages | belongs to a person or an operator, not to one business
stays | account_public_profiles, account_whatsapp_shares | belongs to a person or an operator, not to one business
stays | instance_delegates, instance_notices, instance_owner_claims | belongs to a person or an operator, not to one business
stays | me_calendar_feeds, me_function_preferences, me_meeting_guests | belongs to a person or an operator, not to one business
stays | me_meetings, personal_invoice_group_items, personal_invoice_groups | belongs to a person or an operator, not to one business
stays | platform_admins, presence, privacy_notice_acknowledgments | belongs to a person or an operator, not to one business
stays | profile_birthdays, profiles, public_person_cards | belongs to a person or an operator, not to one business
stays | workspace_creation_requests | belongs to a person or an operator, not to one business
stays | business_old_records, business_names_kept | how far the old records of a business that left are, and the name its partners read
stays | business_departures, business_move_codes, business_move_passes, business_move_tries, business_places | which businesses left this server or have a place on it, and who runs the switch
stays | database_administrators, database_authority_audit, enrolled_installations | how this server works and whom it trusts
stays | federation_inbox_receipts, federation_keys, identity_authority, identity_bindings | how this server works and whom it trusts
stays | identity_federation_clients, identity_status_assertions, identity_status_outbox | how this server works and whom it trusts
stays | installation_features, installation_identity, maintenance_runs, maintenance_state | how this server works and whom it trusts
stays | mcp_clients, mcp_connection_preparations, mcp_connections, mcp_disclosure_maximum | how this server works and whom it trusts
stays | mcp_eligibility_grants, mcp_eligibility_requests, mcp_endpoint_probes | how this server works and whom it trusts
stays | mcp_installation_settings, mcp_limits, mcp_runtime, membership_fact_outbox | how this server works and whom it trusts
stays | membership_fact_state, membership_facts, membership_snapshot_outbox | how this server works and whom it trusts
stays | membership_snapshot_pages, membership_snapshot_watermarks, push_config | how this server works and whom it trusts
stays | workspace_template_audiences, workspace_template_grants | whom the server offers a template to
stays | app_availability_receipts, business_kinds, cash_denominations | a list or a run of the server, the same version has it
stays | counter_country_operations, counter_evidence_kinds | a list or a run of the server, the same version has it
stays | counter_mandatory_operations, currency_reference | a list or a run of the server, the same version has it
stays | deskilo_schema_version, event_type_entries, exchange_rate_sources | a list or a run of the server, the same version has it
stays | export_tables, feature_registry_entries, label_formats | a list or a run of the server, the same version has it
stays | licence_plans, member_column_decisions | a list or a run of the server, the same version has it
stays | payment_reconciliation_schedule, personal_export_tables | a list or a run of the server, the same version has it
stays | public_directory_sources, session_variants, setting_definitions | a list or a run of the server, the same version has it
stays | stock_location_kinds, stock_reasons, stock_units, tax_reference | a list or a run of the server, the same version has it
stays | template_field_entries, trace_reports | a list or a run of the server, the same version has it
$tables$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 2), ',') name where btrim(line) <> '';

create temp table columns_listed as
select btrim(name) as name, btrim(split_part(line, ' | ', 1)) as decision, btrim(split_part(line, ' | ', 3)) as reason
  from regexp_split_to_table($columns$
stays | remote_business_links.out_secret_id, remote_business_links.in_secret_id | names a stored key of this server
stays | purchase_order_mail_settings.has_api_key | says that this server holds a key
travels | remote_orders.fingerprint | says whether two sides hold the same order, no key
travels | remote_business_links.keys_since, remote_business_links.out_key_id | the name or the date of a key, never the key
travels | remote_business_links.in_key_id | the name or the date of a key, never the key
travels | accounting_connections.token_expires_at | a date, not the token
travels | workspaces.invite_code | a taken one is replaced on the new server
travels | retired_invite_codes.code, workspace_whatsapp_links_replaced.code | no longer opens anything, and must not come back
travels | billing_parties.postal_code, billing_parties.country_code | a public code of a place, a money or a measure
travels | counter_evidence.country_code, counter_exemptions.country_code | a public code of a place, a money or a measure
travels | customer_addresses.postal_code, customer_addresses.country_code | a public code of a place, a money or a measure
travels | employment_terms.currency_code, national_channel_acceptances.country_code | a public code of a place, a money or a measure
travels | national_channel_authorisations.country_code, sites.postal_code | a public code of a place, a money or a measure
travels | sites.country_code, suppliers.postal_code, suppliers.country_code | a public code of a place, a money or a measure
travels | vat_filing_profiles.country_code, vat_filing_profiles.tax_office_code | a public code of a place, a money or a measure
travels | workspace_units.un_ece_code, workspaces.country_code | a public code of a place, a money or a measure
travels | workspaces.currency_code, workspaces.postal_code | a public code of a place, a money or a measure
travels | counter_journal_entries.key_id, counter_journal_keys.public_key | the public part, printed or needed to check the journal
travels | counter_tse_transactions.public_key | the public part, printed or needed to check the journal
travels | counter_tse_transactions.qr_code_data | the public part, printed or needed to check the journal
travels | einvoice_deliveries.source_bytes, invoice_transmission_artifacts.bytes | a document as it was sent or received
travels | einvoice_inbox.supplier_endpoint, members.einvoice_endpoint_id | the public address for electronic invoices
travels | members.einvoice_endpoint_scheme | the public address for electronic invoices
travels | accounting_deliveries.identity_key, accounting_deliveries.idempotency_key | keeps a repeated call from acting twice
travels | invoice_transmissions.business_key | keeps a repeated call from acting twice
travels | goods_deliveries.tracking_code | the number of a parcel, for the customer
travels | accounting_maps.map_key, accounting_maps.remote_code, billing_refusals.code | a short name the business or the app gave
travels | book_accounts.code, capability_states.capability_key, charge_codes.code | a short name the business or the app gave
travels | configuration_row_origins.row_key, counter_cash_reasons.code | a short name the business or the app gave
travels | counter_day_closes.site_key, counter_tenders.provider_key | a short name the business or the app gave
travels | customer_groups.code, customer_item_codes.code, expense_categories.code | a short name the business or the app gave
travels | goods_delivery_line_codes.code, item_codes.code, item_groups.quick_key_colour | a short name the business or the app gave
travels | number_sequences.period_key, payment_term_profiles.code | a short name the business or the app gave
travels | purchase_lines.tax_component_keys, service_categories.code | a short name the business or the app gave
travels | services.quick_key_colour, setting_values.key, stock_counts.reason_code | a short name the business or the app gave
travels | stock_handling_units.code, stock_handling_units.label_code | a short name the business or the app gave
travels | stock_locations.code, stock_locations.barcode, stock_lots.lot_code | a short name the business or the app gave
travels | stock_lots.label_code, stock_tags.code, stock_tags.unit_code | a short name the business or the app gave
travels | small_business_till_told.limit_key | a short name the business or the app gave
travels | supplier_contact_roles.code, take_on_rows.key, till_categories.code | a short name the business or the app gave
travels | vat_rates.group_key, workspace_field_definitions.key | a short name the business or the app gave
travels | workspace_field_definitions.group_key, workspace_field_options.key | a short name the business or the app gave
travels | workspace_roles.key, workspace_template_applications.template_key | a short name the business or the app gave
travels | workspace_templates.key, workspace_units.code | a short name the business or the app gave
travels | workspace_clock_days.code | a short name the business or the app gave
stays | einvoice_deliveries.account_hash | the print of an account name, short enough to guess; made again from the new connection
travels | member_badges.token_hash | the print of a long random code; its member switches the badge on again there
travels | seats.nfc_uid | the number of a tag on a desk, readable by anybody who sits there
travels | counter_journal_entries.signature, counter_journal_entries.signature_algo | printed on the document, or needed to check it
travels | counter_tse_clients.serial_number | printed on the document, or needed to check it
travels | counter_tse_transactions.signature_value | printed on the document, or needed to check it
travels | counter_tse_transactions.signature_algorithm | printed on the document, or needed to check it
travels | counter_tse_transactions.signature_counter | printed on the document, or needed to check it
travels | counter_tse_transactions.tss_serial_number | printed on the document, or needed to check it
travels | counter_tse_transactions.client_serial_number, invoices.signature | printed on the document, or needed to check it
travels | invoices.signature_algo | printed on the document, or needed to check it
travels | asset_valuation_batches.source_hash | the print of a whole document or line that travels too
travels | bank_statement_lines.line_hash | the print of a whole document or line that travels too
travels | bank_statement_lines.movement_hash | the print of a whole document or line that travels too
travels | bi_export_evidence.result_hash | the print of a whole document or line that travels too
travels | counter_journal_entries.previous_hash | the print of a whole document or line that travels too
travels | counter_journal_entries.hash, einvoice_deliveries.document_hash | the print of a whole document or line that travels too
travels | einvoice_inbox.document_hash, invoice_transmissions.document_hash | the print of a whole document or line that travels too
travels | invoice_transmissions.binding_hash | the print of a whole document or line that travels too
travels | purchase_sources.original_hash | the print of a whole document or line that travels too
travels | accounting_deliveries.payload_sha256 | the print of a whole document or line that travels too
travels | bank_statements.source_sha256 | the print of a whole document or line that travels too
travels | bi_export_evidence.filter_fingerprint, book_exports.sha256 | the print of a whole document or line that travels too
travels | configuration_choice_events.target_fingerprint | the print of a whole document or line that travels too
travels | counter_fiscal_exports.sha256, counter_journal_keys.fingerprint | the print of a whole document or line that travels too
travels | hmrc_submissions.boxes_sha256, invoice_originals.pdf_sha256 | the print of a whole document or line that travels too
travels | invoice_originals.xml_sha256 | the print of a whole document or line that travels too
travels | invoice_transmission_artifacts.sha256, take_on_batches.sha256 | the print of a whole document or line that travels too
travels | workspace_recovery_evidence.sha256 | the print of a whole document or line that travels too
travels | bi_views.last_request_digest, command_request.digest | the print of a whole request or document, to know it again
travels | counter_offline_sales.digest | the print of a whole request or document, to know it again
travels | customer_order_revisions.content_digest | the print of a whole request or document, to know it again
travels | customer_quote_revisions.content_digest | the print of a whole request or document, to know it again
travels | financial_command_receipts.payload_digest | the print of a whole request or document, to know it again
travels | goods_deliveries.request_digest, purchase_requests.digest | the print of a whole request or document, to know it again
travels | reservation_requests.payload_digest | the print of a whole request or document, to know it again
travels | service_fulfilment_transitions.request_digest | the print of a whole request or document, to know it again
travels | session_requests.digest | the print of a whole request or document, to know it again
travels | space_inquiry_messages.request_digest, stock_counts.digest | the print of a whole request or document, to know it again
travels | stock_returns.digest | the print of a whole request or document, to know it again
travels | business_moves.copy_fingerprint | the print of a whole copy, to know it again
travels | moved_people.code_print | the print of 128 random bits: who has not come yet still can on the next server
travels | moved_people.used_code | opens nothing any more: with its print it proves who came
$columns$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 2), ',') name where btrim(line) <> '';

-- How the rows of a business are found in a table that travels or waits and has no workspace_id. :businesses is its ids, the
-- business and the test room that belongs to it.
create temp table reached as
select split_part(line, ' | ', 1) as name, split_part(line, ' | ', 2) as condition
  from regexp_split_to_table($reached$
workspaces | id = any(:businesses)
privacy_notices | space_id = any(:businesses)
trace_timings | space_id = any(:businesses)
workspace_templates | owner_workspace_id = any(:businesses)
conversation_participants | member_id in (select id from public.members where workspace_id = any(:businesses))
member_employment | member_id in (select id from public.members where workspace_id = any(:businesses))
member_public_contact | member_id in (select id from public.members where workspace_id = any(:businesses))
member_preference_overrides | member_id in (select id from public.members where workspace_id = any(:businesses))
space_inquiry_messages | inquiry_id in (select id from public.space_inquiries where workspace_id = any(:businesses))
guest_participation_audit | participation_id in (select id from public.guest_participations where workspace_id = any(:businesses))
message_events | (message_kind, message_id) in (select 'member_note', id from public.member_notes where workspace_id = any(:businesses) union all select 'inquiry_message', m.id from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id where i.workspace_id = any(:businesses))
message_reactions | (message_kind, message_id) in (select 'member_note', id from public.member_notes where workspace_id = any(:businesses) union all select 'inquiry_message', m.id from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id where i.workspace_id = any(:businesses))
message_stars | (message_kind, message_id) in (select 'member_note', id from public.member_notes where workspace_id = any(:businesses) union all select 'inquiry_message', m.id from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id where i.workspace_id = any(:businesses))
$reached$, '\n') line where btrim(line) <> '';

-- Rows of a travelling table that stay behind all the same; the script says how many.
create temp table left_behind as
select split_part(line, ' | ', 1) as name, split_part(line, ' | ', 2) as condition, split_part(line, ' | ', 3) as reason
  from regexp_split_to_table($left$
member_badges | kind is distinct from 'qr' | the print of the short number of a card, which can be guessed: the card is registered anew
$left$, '\n') line where btrim(line) <> '';

-- A business with such a row is not copied: the row ties it to others. What stands last is said to the operator. What it still has open
-- with another business of the server stops it as well: public.business_move_unfinished answers that, with the numbers of both.
create temp table stops as
select split_part(line, ' | ', 1) as name, split_part(line, ' | ', 2) as condition, split_part(line, ' | ', 3) as said
  from regexp_split_to_table($stops$
workspaces | id = any(:businesses) and organisation_id is not null | it belongs to an organisation: it leaves the organisation first
organisations | head_workspace_id = any(:businesses) | it is the head of an organisation: the organisation gets another head first
$stops$, '\n') line where btrim(line) <> '';

-- Rows of two businesses of one server. They stay there with the one that stays, so the new server has none of the business that came:
-- the tool looks before it keeps a copy.
create temp table shared as
select split_part(line, ' | ', 1) as name, split_part(line, ' | ', 2) as condition
  from regexp_split_to_table($shared$
billing_party_links | workspace_id = any(:businesses) or target_workspace_id = any(:businesses)
billing_party_link_decisions | workspace_id = any(:businesses)
party_links | workspace_id = any(:businesses) or target_workspace_id = any(:businesses)
party_link_decisions | workspace_id = any(:businesses)
interworkspace_orders | workspace_id = any(:businesses) or buyer_workspace_id = any(:businesses)
interworkspace_changes | workspace_id = any(:businesses)
interworkspace_deliveries | workspace_id = any(:businesses)
invoice_link_deliveries | workspace_id = any(:businesses) or target_workspace_id = any(:businesses)
$shared$, '\n') line where btrim(line) <> '';

-- What changes on the way in, and nothing else: the tool compares every other column with the copy before it commits.
-- "person" names a sign-in: the owner's becomes the new one, any other is emptied and noted in moved_people. A row that cannot be
-- without its person waits. "people" are made again there. "taken" changes only when the value is taken. "anew" is said by the server.
create temp table changed as
select btrim(name) as name, btrim(split_part(line, ' | ', 1)) as how, btrim(split_part(line, ' | ', 3)) as reason
  from regexp_split_to_table($changes$
person | business_move_undone.user_id, business_move_undone.ended_by | the sign-in is one of the old server
person | account_field_audience_spaces.user_id, bi_export_evidence.user_id, bi_views.user_id | the sign-in is one of the old server
person | class_guest_keys.account_id, class_teacher_opt_ins.account_id | the sign-in is one of the old server
person | guest_participations.decided_by, guest_participations.guest_user_id | the sign-in is one of the old server
person | invoice_dunning_holds.placed_by, invoice_dunning_holds.released_by | the sign-in is one of the old server
person | members.managed_by, members.user_id, message_events.actor_user_id | the sign-in is one of the old server
person | message_reactions.user_id, message_stars.user_id, national_channel_authorisations.recorded_by | the sign-in is one of the old server
person | privacy_notices.published_by, provider_settlement_reviews.handled_by | the sign-in is one of the old server
person | retention_holds.placed_by, retention_holds.released_by, rights_requests.decided_by | the sign-in is one of the old server
person | rights_requests.requester_user_id, sample_data_batches.created_by, setup_step_drafts.updated_by | the sign-in is one of the old server
person | space_inquiries.requester_user_id, space_inquiry_messages.author_user_id | the sign-in is one of the old server
person | take_on_row_remarks.reader_id, workspace_application_messages.author_user_id | the sign-in is one of the old server
person | workspace_applications.applicant_user_id, workspace_favorites.user_id, workspace_ratings.user_id | the sign-in is one of the old server
person | workspace_recovery_evidence.recorded_by, workspace_setup_journeys.updated_by, workspace_template_applications.applied_by | the sign-in is one of the old server
person | workspace_clocks.set_by, workspace_clock_changes.changed_by | the sign-in is one of the old server
owner | workspaces.created_by | a business is made by a sign-in of its server: the owner's, who starts the move
people | members.person_id, suppliers.person_id | one person across the businesses of a server, a new one for each old one
name | members.managed_name | the name came from the sign-in, which stays behind
taken | workspaces.invite_code | the code to join is one of the whole server
empty | conversations.avatar_path | the picture lies in the folder of the person who put it there, and stays with that person
anew | workspaces.network_id, workspace_favorites.workspace_network_id, account_field_audience_spaces.workspace_network_id | it names the server
anew | guest_participation_audit.id | counted by the server
agree | remote_business_links.state | the partner agrees to the new server with new keys, until then nothing is sent
agree | accounting_connections.status | signed in again on the new server
$changes$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 2), ',') name where btrim(line) <> '';

-- Columns without a key that hold a sign-in of the old server and keep it: moved_people says who it was. The tool looks for every old
-- sign-in in all that it wrote and stops at a column that is neither here nor above.
create temp table keeps_person as
select btrim(name) as name, btrim(split_part(line, ' | ', 2)) as reason
  from regexp_split_to_table($keeps$
*.created_by_user, *.modified_by_user | the stamp of a row, never rewritten
configuration_choice_events.actor_user_id, deployments.actor_user_id, setting_values.changed_by | who did it then
guest_participation_audit.actor_user_id, platform_access_log.user_id | who did it then
employee_bank_revisions.changed_by, employment_terms.changed_by, stock_repacks.made_by | who did it then
guest_passes.sold_by, guest_passes.revoked_by, session_practitioner_accounts.linked_by | who did it then
session_teacher_placements.placed_by, invoice_transmissions.requested_by, invoice_transmissions.resolved_by | who did it then
session_withdrawal_notices.account_id, session_withdrawal_steps.account_id | the proof of a withdrawal
services.value_changes, suppliers.value_changes, supplier_contacts.value_changes, workspace_whatsapp_groups.value_changes | who changed a value last
invoice_match_history.image | the match as it stood before, whole
purchase_requests.result, provenance_envelopes.issuer | the answer and the origin as they were given
moved_people.old_user_id, moved_people.new_user_id, moved_people_places.old_user_id | who the people were
moved_rows_waiting.old_user_id, moved_rows_waiting.record | who the people were
$keeps$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 1), ',') name where btrim(line) <> '';

-- The "person" columns that the confirmation of a person does not fill again, each tried in 1509: moved_people says who it was. Every
-- other one is filled when the row is still there and the column still empty: public.business_move_people_columns() has the list.
create temp table stays_empty as
select btrim(name) as name, btrim(split_part(line, ' | ', 2)) as reason
  from regexp_split_to_table($empty$
workspace_clocks.set_by, workspace_clock_changes.changed_by | the business has real time when it moves, and the old server keeps who chose the date
members.user_id | the membership itself, which the confirmation takes with claimed_at
bi_export_evidence.user_id | the evidence of an export is append-only and only ever forgets its person
business_move_undone.user_id, business_move_undone.ended_by | the person is told on the server where it happened; the history keeps the reason
rights_requests.decided_by | stands on a closed request, and a closed request stays as it is
$empty$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 1), ',') name where btrim(line) <> '';

-- Where a key of the copy may lead outside the business. "reference" is a fixed list of the server; "made" is the owner's sign-in or a
-- person made on the way; "never" is a tie to others, which the tool refuses. A table that is not here is refused as well.
create temp table parents as
select btrim(name) as name, btrim(split_part(line, ' | ', 1)) as decision, btrim(split_part(line, ' | ', 3)) as reason
  from regexp_split_to_table($parents$
reference | counter_country_operations, tax_reference, currency_reference | what the law and the countries say, the same on each server
reference | exchange_rate_sources, session_variants, setting_definitions, stock_location_kinds, stock_reasons | a list that comes with the version
made | auth.users, directory_people | the owner's sign-in there, and the people this move makes
never | organisations | a group of businesses of one server
$parents$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 2), ',') name where btrim(line) <> '';

-- The counters of the whole server. "lifted" goes above the value of the old server, so that no number a record of the business has
-- is given again; "stays" counts something that does not travel or gets a new number.
-- Which columns name a stored file. "path": the whole path in the bucket. "print": the file lies under the business and this print.
-- "person": the file lies in the folder of a person and stays. "none": a word, no file. The files below the folder of the business
-- travel whether a row names them or not; a design names its pictures inside its text, and they lie in that folder as well.
create temp table paths_listed as
select btrim(name) as name, btrim(split_part(line, ' | ', 1)) as how, btrim(split_part(line, ' | ', 3)) as bucket, btrim(split_part(line, ' | ', 4)) as reason
  from regexp_split_to_table($paths$
path | levels.background_path, plan_images.storage_path | floor-plans | the picture under a plan or on it
path | invoice_originals.path | invoice-originals | the invoice as it was issued
path | tax_exemption_certificates.file_path | documents | a bucket no server has; the app leaves the column empty
print | bank_statements.source_sha256 | bank-statements | the file the bank gave; one imported long ago has none
person | conversations.avatar_path | avatars | the picture of a group lies in the folder of the person who put it there
none | bank_statements.file_name, einvoice_deliveries.file_name, take_on_batches.file_name | - | the name a file had when it was read
none | einvoice_deliveries.file_type, invoice_transmission_artifacts.file_name | - | the bytes stand in the row itself
none | workspace_documents.url | - | an address on the web, no file of this server
none | invoice_match_history.image, stock_locations.address_path | - | the row as it was, and the way to a shelf
$paths$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 2), ',') name where btrim(line) <> '';
create temp table counters as
select btrim(name) as name, btrim(split_part(line, ' | ', 1)) as decision, btrim(split_part(line, ' | ', 3)) as reason
  from regexp_split_to_table($counters$
lifted | invoice_qrr_seq | the reference on a Swiss payment slip
lifted | invoice_match_history_seq_seq, member_term_changes_seq_seq | the order in which it happened
lifted | configuration_choice_events_place_seq, session_sale_allocations_ord_seq, session_withdrawal_steps_ord_seq | the order in which it happened
stays | database_authority_audit_id_seq, mcp_endpoint_probes_id_seq, realtime_deletions_id_seq | counts records of the server
stays | export_tables_ord_seq, personal_export_tables_ord_seq | the order of a fixed list
stays | membership_fact_revision, identity_status_revision | a mark for what the server remembers
stays | guest_participation_audit_id_seq | its rows get a new number
$counters$, '\n') line, regexp_split_to_table(split_part(line, ' | ', 2), ',') name where btrim(line) <> '';

-- Every column that may hold a key, by its name or its type: "table.column".
create function pg_temp.flagged() returns table (name text) language sql stable as $flagged$
  select c.relname || '.' || a.attname
    from pg_catalog.pg_class c join pg_catalog.pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
     and (a.attname ~ '(secret|token|key|code|hash|nonce|cipher|endpoint|digest|sha256|fingerprint|signature|serial|uid|(^|_)pin(_|$))' or a.attname = 'config' or a.atttypid = 'bytea'::regtype)
$flagged$;
create function pg_temp.undecided() returns setof text language sql stable as $$
  select n collate "default" from (
  (select c.relname::text from pg_catalog.pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
   except select name from tables_listed)
  union all
  (select f.name from pg_temp.flagged() f join tables_listed t on t.name = split_part(f.name, '.', 1) and t.decision in ('travels', 'waits')
   except select name from columns_listed)) found(n)
  order by n collate "C"
$$;
create function pg_temp.needless() returns setof text language sql stable as $$
  select n collate "default" from (
  (select name from tables_listed
   except select c.relname::text from pg_catalog.pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p'))
  union all
  (select name from columns_listed
   except select f.name from pg_temp.flagged() f join tables_listed t on t.name = split_part(f.name, '.', 1) and t.decision in ('travels', 'waits'))) found(n)
  order by n collate "C"
$$;
-- Tables in the copy whose rows nobody would find, and lines that find rows of a table that is not in it.
create function pg_temp.unreached() returns setof text language sql stable as $$
  select coalesce(t.name, r.name) collate "default"
    from (select l.name from tables_listed l
           where l.decision in ('travels', 'waits') and not exists (
             select 1 from pg_catalog.pg_attribute a
              where a.attrelid = to_regclass(format('public.%I', l.name)) and a.attname = 'workspace_id' and not a.attisdropped)) t
    full join reached r on r.name = t.name
   where t.name is null or r.name is null order by 1
$$;
-- Runs every condition once for a business that is not there: a condition that names no column any more fails here.
create function pg_temp.conditions_run() returns integer language plpgsql as $$
declare r record; n integer; total integer := 0;
begin
  for r in select name, condition from reached union all select name, condition from stops
           union all select name, condition from shared
           union all select name, '(' || condition || ') and false' from left_behind loop
    execute format('select count(*) from public.%I where %s', r.name, replace(r.condition, ':businesses', 'array[gen_random_uuid()]')) into n;
    total := total + n;
  end loop;
  return total;
end $$;

select is_empty('select * from pg_temp.undecided()', 'every table, and every column that may hold a key, says whether it travels');
select is_empty('select * from pg_temp.needless()', 'a line whose table or column is gone or no longer in question is taken out');
select is_empty('select name from (select name from tables_listed union all select name from columns_listed) l group by name having count(*) > 1',
                'nothing is decided twice');
select is_empty($$select name from tables_listed where decision not in ('travels', 'waits', 'anew', 'stays') or length(reason) < 12
                  union all select name from columns_listed where decision not in ('travels', 'stays') or length(reason) < 12$$,
                'each line has one of the decisions and its reason');
-- what is made anew stands in the list the owner reads after the move
select is_empty($$select name from tables_listed where decision = 'anew'
                  except select unnest(tables) from public.business_connection_kinds()$$,
                'each table that is made anew has its place in business_connection_kinds');
select is_empty('select * from pg_temp.unreached()', 'each table in the copy has a way from the business to its rows');
select is(pg_temp.conditions_run(), 0, 'each condition runs, and finds nothing for a business that is not there');
select is_empty($$select s.name from stops s join tables_listed t using (name) where t.decision <> 'stays' and s.name <> 'workspaces'$$,
                'what belongs to two businesses is not in the copy');
select results_eq($$select name from shared order by name collate "C"$$, $$select name from tables_listed where reason like 'a row of two businesses%' order by name collate "C"$$,
                  'each table of two businesses says how its rows are found');

select is_empty($$select l.name from left_behind l left join tables_listed t using (name) where t.decision is null or t.decision not in ('travels', 'waits') or length(l.reason) < 12$$,
                'only rows of a table in the copy are left behind, with the reason');

-- Both ways: the keys to a sign-in and to a person of the server against the list, and the counters against theirs.
create function pg_temp.people_open() returns setof text language sql stable as $$
  with keys as (select c.conrelid::regclass::text || '.' || a.attname as name
                  from pg_catalog.pg_constraint c join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
                  join tables_listed t on t.name = c.conrelid::regclass::text and t.decision in ('travels', 'waits')
                 where c.contype = 'f' and c.confrelid in ('auth.users'::regclass, 'public.directory_people'::regclass)),
       said as (select name from changed where how in ('person', 'owner', 'people'))
  select n collate "default" from ((select name from keys except select name from said) union all (select name from said except select name from keys)) x(n)
$$;
create function pg_temp.counters_open() returns setof text language sql stable as $$
  with there as (select sequencename::text as name from pg_catalog.pg_sequences where schemaname = 'public')
  select n collate "default" from ((select name from there except select name from counters) union all (select name from counters except select name from there)) x(n)
$$;
create function pg_temp.parents_open() returns setof text language sql stable as $$
  with keys as (select distinct c.confrelid::regclass::text as name from pg_catalog.pg_constraint c join tables_listed t on t.name = c.conrelid::regclass::text and t.decision in ('travels', 'waits')
                 where c.contype = 'f' and not exists (select 1 from tables_listed p where p.name = c.confrelid::regclass::text and p.decision in ('travels', 'waits')))
  select n collate "default" from ((select name from keys except select name from parents) union all (select name from parents except select name from keys)) x(n)
$$;
select is_empty('select * from pg_temp.parents_open()', 'each table outside the business that a key of the copy leads to has its line');
select is_empty('select * from pg_temp.people_open()', 'each key to a sign-in or a person says what becomes of it on the way, and no line is left over');
-- The columns of the copy whose name says that they may name a stored file, against their lines, and those the app lists with a bucket.
create function pg_temp.paths_open() returns setof text language sql stable as $$
  with there as (
    select c.relname || '.' || a.attname as name
      from pg_catalog.pg_class c join pg_catalog.pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
      join tables_listed t on t.name = c.relname and t.decision in ('travels', 'waits')
     where c.relnamespace = 'public'::regnamespace and a.atttypid in ('text'::regtype, 'varchar'::regtype, 'text[]'::regtype, 'jsonb'::regtype)
       and a.attname ~ '(^|_)(paths?|files?|avatars?|photos?|pictures?|images?|logos?|buckets?|objects?|urls?|uri|thumbnail|media|attachments?|storage)(_|$)'),
  said as (select name from paths_listed where how <> 'print'),
  app as (select c.table_name || '.' || c.column_name as name, c.bucket from public.storage_path_columns() c
            join tables_listed t on t.name = c.table_name and t.decision in ('travels', 'waits'))
  select n collate "default" from (
    (select name from there except select name from said) union (select name from said except select name from there)
    union select a.name from app a where not exists (select 1 from paths_listed p where p.name = a.name and p.bucket = a.bucket and p.how in ('path', 'person'))) x(n)
  order by n collate "C"
$$;
select is_empty('select * from pg_temp.paths_open()', 'each column that may name a stored file says in which bucket, and no line is left over');
select is_empty($$select name from paths_listed l where how not in ('path', 'print', 'person', 'none') or length(reason) < 12 or not exists (
  select 1 from pg_catalog.pg_attribute a where a.attrelid = to_regclass('public.' || split_part(l.name, '.', 1)) and a.attname = split_part(l.name, '.', 2) and not a.attisdropped)$$,
  'each of these lines names a column that is there, and its reason');
select is_empty('select * from pg_temp.counters_open()', 'each counter of the server says whether it is lifted');
select is_empty($$select name from (select name, reason from changed union all select name, reason from keeps_person union all select name, reason from counters) l
                   where split_part(name, '.', 1) <> '*' and position('.' in name) > 0
                     and not exists (select 1 from pg_catalog.pg_attribute a where a.attrelid = to_regclass('public.' || split_part(l.name, '.', 1)) and a.attname = split_part(l.name, '.', 2) and not a.attisdropped)
                      or length(reason) < 12$$, 'each of these lines names a column that is there, and its reason');
create sequence public.move_added_on_purpose_seq;
select results_eq('select * from pg_temp.counters_open()', array['move_added_on_purpose_seq'], 'a counter of the server nobody decided about is named');
drop sequence public.move_added_on_purpose_seq;
create table public.move_file_on_purpose (workspace_id uuid, photo_path text, title text);
insert into tables_listed values ('move_file_on_purpose', 'travels', 'added on purpose');
select results_eq('select * from pg_temp.paths_open()', array['move_file_on_purpose.photo_path'], 'a new column that may name a stored file is named');
delete from tables_listed where name = 'move_file_on_purpose';
drop table public.move_file_on_purpose;
create table public.move_person_on_purpose (workspace_id uuid, seen_by uuid references auth.users(id), of_admin uuid references public.account_groups(id));
insert into tables_listed values ('move_person_on_purpose', 'travels', 'added on purpose');
select results_eq('select * from pg_temp.people_open()', array['move_person_on_purpose.seen_by'], 'and so is a new key to a sign-in');
select results_eq('select * from pg_temp.parents_open()', array['account_groups'], 'and a new key that leads out of the business');
delete from tables_listed where name = 'move_person_on_purpose';
drop table public.move_person_on_purpose;

-- What the confirmation of a person writes, against the lists: public.business_move_people_columns() trusts no copy.
create function pg_temp.of_person() returns table (name text, not_null boolean) language sql stable as $$
  select c.name, a.attnotnull or t.decision = 'waits' and a.attname <> 'decided_by'
    from changed c join tables_listed t on t.name = split_part(c.name, '.', 1)
    join pg_catalog.pg_attribute a on a.attrelid = ('public.' || split_part(c.name, '.', 1))::regclass and a.attname = split_part(c.name, '.', 2) where c.how = 'person'
$$;
select set_eq($$select table_name || '.' || column_name from public.business_move_people_columns() where how = 'fills' union all select name from stays_empty$$,
  'select name from pg_temp.of_person() where not not_null', 'every emptied column is filled when its person confirms, or has a reason why not');
select set_eq($$select table_name || '.' || column_name from public.business_move_people_columns() where how = 'waits' and column_name is not null$$,
  'select name from pg_temp.of_person() where not_null', 'every row that cannot be without its person has its place in the list');
select set_eq($$select table_name from public.business_move_people_columns() where how = 'waits'$$,
  $$select name from tables_listed where decision = 'waits' union select split_part(name, '.', 1) from pg_temp.of_person() where not_null$$, 'and so has every table that waits');
select set_eq($$select table_name || '.' || c from public.business_move_people_columns(), unnest(columns) c where how = 'waits'$$,
  $$select l.table_name || '.' || a.attname from public.business_move_people_columns() l join pg_catalog.pg_attribute a on a.attrelid = ('public.' || l.table_name)::regclass and a.attnum > 0 and not a.attisdropped
     where l.how = 'waits' and a.attname not in ('created_datetime', 'modified_datetime', 'created_by_user', 'modified_by_user', 'company_id', 'site_id')
       and not exists (select 1 from changed c where c.name = l.table_name || '.' || a.attname and c.how = 'anew')
       and not exists (select 1 from columns_listed s where s.name = l.table_name || '.' || a.attname and s.decision = 'stays')$$,
  'a row that waited is written with every column but its stamps and what the server says anew');
select is_empty($$select name from stays_empty where length(reason) < 12$$, 'each column that stays empty has its reason');

-- The rule can fail: a new table, then its columns, are named until they have their lines, and the lines when they are not needed.
create table public.move_added_on_purpose (workspace_id uuid, api_token text, plain text);
select results_eq('select * from pg_temp.undecided()', array['move_added_on_purpose'], 'a table nobody decided about is named');
insert into tables_listed values ('move_added_on_purpose', 'travels', 'added on purpose');
select results_eq('select * from pg_temp.undecided()', array['move_added_on_purpose.api_token'], 'and then its column that may hold a key, not the plain one');
insert into columns_listed values ('move_added_on_purpose.api_token', 'stays', 'added on purpose');
select is_empty('select * from pg_temp.undecided()', 'with both lines nothing is open');
alter table public.move_added_on_purpose drop column workspace_id;
select results_eq('select * from pg_temp.unreached()', array['move_added_on_purpose'], 'a table in the copy that names no business is named');
alter table public.move_added_on_purpose drop column api_token;
select results_eq('select * from pg_temp.needless()', array['move_added_on_purpose.api_token'], 'a line for a column that is gone is named');
drop table public.move_added_on_purpose;
select results_eq('select * from pg_temp.needless()', array['move_added_on_purpose', 'move_added_on_purpose.api_token'], 'and so is one for a table that is gone');

select * from finish();
rollback;
