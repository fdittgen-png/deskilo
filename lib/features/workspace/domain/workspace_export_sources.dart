// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2859 — what the workspace workbook (`workspace_excel.dart`) carries, as
// data: each source table, the sheet it lands on, the columns whose value
// reaches the sheet (resolved references count: a member id written as the
// member's name), and whether every row goes out. The export coverage lint
// reads this instead of a list of its own, and measures it against the
// columns the migrations leave behind.
import 'package:meta/meta.dart';

import 'workspace_export_sources_money.dart';
import 'workspace_export_sources_sessions.dart';
import 'workspace_export_sources_stock.dart';

/// One table the workbook reads.
class ExportSource {
  const ExportSource(
    this.table, {
    required this.sheets,
    required this.columns,
    this.partial,
    this.headers = const {},
  }) : everyColumn = false;

  /// #2860 — a table `export_workspace_records` (0540; its list is rows of `export_tables` since 1047) writes whole: every
  /// column the schema holds, on a sheet named after the table.
  const ExportSource.everyColumn(this.table)
      : sheets = const [],
        columns = const {},
        partial = null,
        headers = const {},
        everyColumn = true;

  /// The `public.<table>` the rows come from.
  final String table;

  /// The sheets its values land on.
  final List<String> sheets;

  /// The table's columns whose values reach a sheet.
  final Set<String> columns;

  /// #3989 — the name a column goes by on its sheet where it is not the
  /// column's own: `total_cents` is the sheet's `total`, a member id is its
  /// `member`, a field of the Overview is a row named so. The coverage lint
  /// reads the sheet the writer builds and fails on a declared column that
  /// neither its own name nor this name finds there.
  final Map<String, String> headers;

  /// Null when every row of the table is written; otherwise which rows are,
  /// as a sentence. A partial source is counted until it carries every row.
  final String? partial;

  /// Every column of the table travels, whatever the schema adds later.
  final bool everyColumn;
}

/// Every source of the workspace workbook (#395, #1310).
@visibleForTesting
const List<ExportSource> workspaceExportSources = [
  ExportSource(
    'workspaces',
    headers: {
      'country_code': 'country',
      'currency_code': 'currency',
      'invite_code': 'workspace_code',
      'feature_flags': 'feature',
    },
    sheets: ['Overview', 'Features'],
    columns: {
      'id',
      'name',
      'country_code',
      'currency_code',
      'timezone',
      'invite_code',
      'vat_regime',
      'vat_id',
      'legal_id',
      'street',
      'postal_code',
      'city',
      'paper',
      'accounting_journals',
      'feature_flags',
    },
  ),
  ExportSource(
    'levels',
    headers: {
      'price_cents': 'price',
    },
    sheets: ['Levels'],
    columns: {'id', 'name', 'sort_order', 'bookable_as_whole', 'price_cents'},
  ),
  ExportSource(
    'offices',
    headers: {
      'level_id': 'level',
      'w': 'width',
      'h': 'height',
      'price_cents': 'price',
    },
    sheets: ['Offices', 'Desks'],
    columns: {
      'id',
      'level_id',
      'name',
      'area_kind',
      'x',
      'y',
      'w',
      'h',
      'color',
      'bookable_as_whole',
      'price_cents',
    },
  ),
  ExportSource(
    'desks',
    headers: {
      'office_id': 'office',
      'w': 'width',
      'h': 'height',
      'price_cents': 'price',
    },
    sheets: ['Desks', 'Seats'],
    columns: {
      'id',
      'office_id',
      'name',
      'x',
      'y',
      'w',
      'h',
      'bookable_as_whole',
      'price_cents',
    },
  ),
  ExportSource(
    'seats',
    headers: {
      'desk_id': 'desk',
    },
    sheets: ['Seats'],
    columns: {
      'id',
      'desk_id',
      'name',
      'x',
      'y',
      'orientation',
      'chair',
      'amenities',
      'blocked_from',
      'blocked_to',
      'resource_kind',
      'capacity',
      'parking_kind',
      'slot_minutes',
    },
  ),
  ExportSource(
    'members',
    headers: {
      'id': 'member_id',
      'user_id': 'name',
      'is_owner': 'owner',
      'is_admin': 'admin',
      'is_kiosk': 'kiosk',
      'managed_identity': 'first_name', 'payment_term_profile_id': 'payment_term_profile',
    },
    sheets: ['Users'],
    columns: {
      'id',
      'user_id',
      'status',
      'is_owner',
      'is_admin',
      'is_kiosk',
      'subscription_pct',
      'overage_policy',
      'member_number',
      'joined_at',
      'co_owner',
      'vat_treatment',
      'payment_terms', 'payment_term_profile_id', // #4522: written by the profile's code
      // the billing facts of a customer, its last VAT number check included
      'default_payment_method', 'one_time', 'customer_capacity',
      'einvoice_endpoint_id', 'einvoice_endpoint_scheme',
      'vies_vat_id', 'vies_status', 'vies_consultation', 'vies_checked_at', 'vies_detail',
      'managed_identity',
    },
  ),
  ExportSource(
    'profiles',
    headers: {
      'display_name': 'name',
      'country_code': 'country',
      'whatsapp_typed': 'whatsapp',
    },
    sheets: ['Users'],
    columns: {
      'display_name',
      'country_code',
      'vat_id',
      'address',
      'whatsapp',
      // #3650 — what the owner typed for it.
      'whatsapp_typed',
      'first_name',
      'last_name',
      'company',
      'street',
      'postal_code',
      'city',
      'email',
      'phone',
      'legal_id',
    },
    partial: 'the profiles of this workspace\'s members only',
  ),
  ExportSource(
    'reservations',
    headers: {
      'member_id': 'member',
      'seat_id': 'space',
      'desk_id': 'space',
      'office_id': 'space',
      'level_id': 'space',
    },
    sheets: ['Reservations', 'Check-ins'],
    columns: {
      'id',
      'member_id',
      'seat_id',
      'desk_id',
      'office_id',
      'level_id',
      'starts_at',
      'ends_at',
      'status',
      'series_id',
      'series_pattern',
      'checked_in_at',
      'checked_out_at',
    },
  ),
  ExportSource(
    'ledger_entries',
    headers: {
      'member_id': 'member',
      'amount_cents': 'amount',
      'created_at': 'recorded_at',
    },
    sheets: ['Ledger', 'Payments', 'Services'],
    columns: {
      'id',
      'member_id',
      'kind',
      'category',
      'amount_cents',
      'period',
      'occurred_on',
      'created_at',
      'description', 'allocation_mode', // #4165 spent by the month rules or only by allocations
    },
  ),
  ExportSource(
    'payment_intents',
    headers: {
      'member_id': 'member',
      'amount_cents': 'amount',
      'created_at': 'recorded_at',
      'status': 'state',
    },
    sheets: ['Payments'],
    columns: {
      'member_id',
      'amount_cents',
      'period',
      'created_at',
      'provider',
      'order_id',
      'status',
      // #3905 — a reversal at the provider, when and why.
      'reversed_at',
      'reversal_reason', 'allocation_mode', // #4165 the same, for a payment
    },
  ),
  ExportSource(
    'events',
    headers: {
      'subject_member_id': 'subject',
      'actor_member_id': 'actor',
      'payload': 'details',
    },
    sheets: ['Events', 'Decisions', 'Payments', 'Services'],
    columns: {
      'id',
      'type',
      'action',
      'status',
      'subject_member_id',
      'actor_member_id',
      'payload',
      'created_at',
      'decided_at',
    },
  ),
  ExportSource(
    'event_decisions',
    headers: {
      'member_id': 'decided_by',
      'decided_by_system': 'by_system',
    },
    sheets: ['Decisions'],
    columns: {
      'event_id',
      'member_id',
      'decision',
      'decided_by_system',
      'decided_at',
      'reason',
    },
  ),
  ExportSource(
    'services',
    headers: {
      'price_cents': 'price',
      'promo_price_cents': 'promo_price', // #4681
      'offer_fees_cents': 'offer_fees', // #2833
    },
    sheets: ['Service catalog'],
    columns: {
      'id', 'name', 'price_cents', 'active',
      // #3552 — what a service says about itself.
      'category', 'duration_minutes', 'description', 'is_public', 'sort_order',
      // #3824 — what the item is to the goods ledger.
      'purchasable', 'stockable', 'sellable', 'inventory_unit', 'tracking',
      'shelf_life_days',
      // #3630 — how it is offered as a session.
      'offered_as', 'usual_capacity', 'level', 'room_kind', 'delivery', 'session_join', // and how its classes are joined
      // #3632 — the booking rules a service sets for itself.
      'session_opens_days', 'session_closes_minutes', 'session_cancel_hours', 'session_late_cost',
      'session_no_show_cost', 'session_max_places', 'session_waiting_list', 'session_promote_until_minutes', 'session_deposit_percent',
      // #4681 — its promotional price and its days.
      'promo_price_cents', 'promo_from', 'promo_until',
      'session_min_participants', 'session_buffer_before_minutes', 'session_buffer_after_minutes', 'session_step_minutes', // #3637
      // #2833 — the terms its public price is compared by.
      'offer_unit', 'offer_resource', 'offer_party_size', 'offer_eligibility', 'offer_fees_cents',
    },
  ),
  ...workspaceMoneyExportSources,
  // #2860 — written whole by export_workspace_records (0540).
  ExportSource.everyColumn('sites'),
  ExportSource.everyColumn('fee_bands'),
  ExportSource.everyColumn('packages'),
  ExportSource.everyColumn('credit_products'),
  ExportSource.everyColumn('vat_rates'),
  ExportSource.everyColumn('accessories'),
  ExportSource.everyColumn('seat_accessories'),
  ExportSource.everyColumn('closure_days'),
  ExportSource.everyColumn('validation_policies'),
  ExportSource.everyColumn('workspace_roles'),
  ExportSource.everyColumn('workspace_role_members'),
  ExportSource.everyColumn('workspace_field_definitions'),
  ExportSource.everyColumn('workspace_field_values'),
  ExportSource.everyColumn('number_sequences'),
  ExportSource.everyColumn('charging_stations'),
  ExportSource.everyColumn('plan_images'),
  ExportSource.everyColumn('setting_values'),
  ExportSource.everyColumn('member_credits'),
  ExportSource.everyColumn('member_credit_uses'),
  ExportSource.everyColumn('price_negotiations'),
  ExportSource.everyColumn('quota_extensions'),
  // #3308 — the passes the space sells and the passes it sold.
  ExportSource.everyColumn('guest_pass_offers'),
  ExportSource.everyColumn('guest_passes'),
  ExportSource.everyColumn('usage_records'),
  ExportSource.everyColumn('invoice_matches'),
  ExportSource.everyColumn('invoice_reminders'),
  ExportSource.everyColumn('invoice_dunning_holds'), ExportSource.everyColumn('invoice_line_tracks'), ExportSource.everyColumn('workspace_units'), ExportSource.everyColumn('unit_conversions'), ExportSource.everyColumn('expense_categories'), ExportSource.everyColumn('supplier_contact_roles'), ExportSource.everyColumn('supplier_contacts'), ExportSource.everyColumn('payment_term_profiles'), ExportSource.everyColumn('service_categories'), ExportSource.everyColumn('accounting_export_profiles'), ExportSource.everyColumn('vat_filing_profiles'), ExportSource.everyColumn('retention_policies'), ExportSource.everyColumn('privacy_data_stores'), // #4436, #4442, #4512, #4518, #4522, #4529, #4534
  ExportSource.everyColumn('tax_exemption_certificates'),
  ExportSource.everyColumn('suppliers'),
  // #4164 — the billing identity of each customer the business invoices.
  ExportSource.everyColumn('billing_parties'),
  // #4168 — the links the business asked between its billing customers and the businesses they are.
  ExportSource.everyColumn('billing_party_links'), ExportSource.everyColumn('billing_party_link_decisions'),
  // #4565 — the link codes the business gave its suppliers (their hashes, never the codes).
  ExportSource.everyColumn('billing_party_link_codes'),
  ExportSource.everyColumn('party_links'), ExportSource.everyColumn('party_link_decisions'), // #4690 teachers', suppliers'
  // #4166 — the customer quotes, what was sent, what was decided, what was invoiced.
  ExportSource.everyColumn('customer_quotes'), ExportSource.everyColumn('customer_quote_revisions'),
  ExportSource.everyColumn('customer_quote_decisions'), ExportSource.everyColumn('customer_quote_conversions'),
  // #4623 — the sales orders, revisions (a confirmed one as frozen), the invoice each became; the customers' contacts
  ExportSource.everyColumn('customer_orders'), ExportSource.everyColumn('customer_order_revisions'),
  // Who said that goods sent abroad take the home VAT, and why: the evidence behind the VAT of these quotes and orders.
  ExportSource.everyColumn('goods_home_vat_records'),
  ExportSource.everyColumn('customer_order_invoicings'), ExportSource.everyColumn('customer_contacts'),
  ExportSource.everyColumn('people_told_apart'),
  ExportSource.everyColumn('record_joinings'),
  ExportSource.everyColumn('customer_groups'), // the groups the customers are sorted into
  ExportSource.everyColumn('customer_addresses'), // the addresses kept beside the billed one
  ExportSource.everyColumn('customer_vat_numbers'), // the VAT numbers of other countries, beside the first one
  ExportSource.everyColumn('goods_proof_records'), // the papers of goods invoiced without VAT
  ExportSource.everyColumn('remote_orders'), // the orders sent to and received from businesses on other servers
  ExportSource.everyColumn('sales_policy_overrides'), // what a group or a customer says of partial deliveries
  ExportSource.everyColumn('freelance_projects'), ExportSource.everyColumn('project_entries'), // #5004 projects, entries
  ExportSource.everyColumn('project_tasks'), ExportSource.everyColumn('project_task_links'), // their schedules
  ExportSource.everyColumn('project_milestones'), ExportSource.everyColumn('project_milestone_changes'), // what they deliver
  // of the client records only the holds, for their administrator, and who exported or disposed of a record, for whoever holds
  // auditClientRecords; a record, its notes, consents and assignments are handed over by client_record_export_v1
  ExportSource.everyColumn('client_record_holds'), ExportSource.everyColumn('client_record_exports'),
  ExportSource.everyColumn('client_record_disposals'),
  // the terms and the bank accounts of the employed, for whoever holds managePay
  ExportSource.everyColumn('employment_terms'), ExportSource.everyColumn('employee_bank_revisions'),
  // #4178 — the engagements of the services ordered, their steps and the invoice
  // lines that billed a direct commitment.
  ExportSource.everyColumn('service_fulfilments'), ExportSource.everyColumn('service_fulfilment_transitions'),
  ExportSource.everyColumn('service_fulfilment_invoice_links'),
  ExportSource.everyColumn('purchase_documents'), ExportSource.everyColumn('purchase_lines'),
  ExportSource.everyColumn('purchase_obligations'),
  // What a supplier owes for a credit note above its bill.
  ExportSource.everyColumn('purchase_supplier_credits'),
  // The money a supplier paid back for it.
  ExportSource.everyColumn('purchase_supplier_refunds'),
  // The money of the till: what arrived at the bank, and the bills it paid.
  ExportSource.everyColumn('till_deposit_matches'),
  ExportSource.everyColumn('till_card_matches'),
  ExportSource.everyColumn('till_bill_payments'),
  // The limits for small businesses somebody confirmed to be passed only because the till counts.
  ExportSource.everyColumn('small_business_till_told'),
  // The date a test business stands on, who chose which one, and which jobs ran for its days.
  ExportSource.everyColumn('workspace_clocks'),
  ExportSource.everyColumn('workspace_clock_changes'),
  ExportSource.everyColumn('workspace_clock_days'),
  // The costs and the income booked from a bank movement without a bill.
  ExportSource.everyColumn('bank_line_entries'),
  // #3307 — the orders to the suppliers.
  ExportSource.everyColumn('purchase_orders'),
  ExportSource.everyColumn('purchase_order_lines'),
  ExportSource.everyColumn('purchase_order_sends'),
  ExportSource.everyColumn('purchase_order_receipts'),
  ExportSource.everyColumn('purchase_order_receipt_lines'),
  // #3824 — the goods ledger.
  ExportSource.everyColumn('item_units'),
  ExportSource.everyColumn('item_codes'),
  // #4169 — the variants and the supplier's article.
  ExportSource.everyColumn('item_dimensions'),
  ExportSource.everyColumn('item_dimension_values'),
  ExportSource.everyColumn('item_variants'),
  ExportSource.everyColumn('item_variant_values'),
  ExportSource.everyColumn('supplier_item_mappings'),
  // Each refund and each dispute a payment provider reported, and what the business said it was.
  ExportSource.everyColumn('payment_adjustments'),
  ExportSource.everyColumn('payment_adjustment_answers'),
  // #4171 — what was put away from a delivery.
  ExportSource.everyColumn('stock_receipt_allocations'),
  // #4184, #4185, #4367, #4476 — the counter: receipts, lines, tenders, refunds, tills, sessions, cash entries, day closes, copies.
  ExportSource.everyColumn('counter_receipts'), ExportSource.everyColumn('counter_receipt_lines'), ExportSource.everyColumn('counter_tenders'), ExportSource.everyColumn('counter_refunds'), ExportSource.everyColumn('counter_payment_reversals'),
  ExportSource.everyColumn('counter_tills'), ExportSource.everyColumn('counter_till_sessions'), ExportSource.everyColumn('counter_cash_entries'), ExportSource.everyColumn('counter_day_closes'), ExportSource.everyColumn('counter_offline_sales'), ExportSource.everyColumn('counter_receipt_copies'),
  ExportSource.everyColumn('counter_discount_approvals'), ExportSource.everyColumn('counter_second_person_approvals'), // #4575 -- who approved a discount above the limit, a refund or a cash difference
  ...workspaceSessionExportSources, // the studio's rooms, practitioners, classes, bookings and timetable
  ...workspaceStockExportSources, // the tags, the stock, its counts and transfers, and the deliveries
  // #4371 — the French till journal, the keys that signed it and its perpetual totals.
  ExportSource.everyColumn('counter_journal_keys'),
  ExportSource.everyColumn('counter_journal_entries'),
  ExportSource.everyColumn('counter_grand_totals'),
  ExportSource.everyColumn('outgoing_payments'),
  ExportSource.everyColumn('expense_schedules'),
  ExportSource.everyColumn('expense_occurrences'),
  ExportSource.everyColumn('expense_repartitions'),
  ExportSource.everyColumn('premises_leases'),
  ExportSource.everyColumn('lease_terms'),
  ExportSource.everyColumn('lease_places'),
  ExportSource.everyColumn('level_sites'),
  // The WhatsApp groups, the roles they are for and the conversations tied to one, to whoever holds workspaceSettings.
  ExportSource.everyColumn('workspace_whatsapp_groups'), ExportSource.everyColumn('workspace_whatsapp_group_roles'),
  ExportSource.everyColumn('conversation_whatsapp_groups'),
  ExportSource.everyColumn('lease_settlements'),
  ExportSource.everyColumn('room_rentals'),
  ExportSource.everyColumn('room_rental_fees'),
  ExportSource.everyColumn('workspace_assets'),
  ExportSource.everyColumn('asset_valuation_batches'),
  ExportSource.everyColumn('asset_valuation_rows'), ...workspaceTakeOnExportSources, // and the files from another system
  ExportSource.everyColumn('book_profiles'),
  ExportSource.everyColumn('book_accounts'),
  ExportSource.everyColumn('book_mappings'),
  ExportSource.everyColumn('book_periods'),
  // how the fees of payment providers are taxed, and the VAT status of the business by the day
  ExportSource.everyColumn('provider_fee_kinds'), ExportSource.everyColumn('workspace_vat_statuses'),
  ExportSource.everyColumn('vat_declarations'),
  ExportSource.everyColumn('einvoice_inbox'), ExportSource.everyColumn('einvoice_deliveries'), ExportSource.everyColumn('invoice_link_deliveries'),
  ExportSource.everyColumn('guest_participations'),
  ExportSource.everyColumn('rights_requests'),
  // #4674 — the requests the money commands answered once, to whoever holds workspaceSettings.
  ExportSource.everyColumn('command_request'),
  // #3636 — the planner's drafts, to whoever manages the services.
  ExportSource.everyColumn('session_change_sets'), ...workspaceOrderExportSources, // and the orders' ship days
];
