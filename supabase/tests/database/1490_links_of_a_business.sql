-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Whose is a record that another one names? A foreign key between two tables with a workspace_id carries workspace_id on both
-- sides, so that the database itself keeps both ends in the same business. The keys that do not are written down here, one line
-- each: "table.column -> table". Read from the catalogue and compared both ways: a new key says whose it is, and a line whose key
-- is gone or repaired goes as well.
--
-- For a red line: give the key its workspace_id. Only a key that is MEANT to join two businesses gets a line of its own, in the
-- second list, with its reason. The first list takes no new line: its number only goes down.
-- scripts/links_of_a_business.py reads the question and the second list from this file and counts, for each other key, the
-- records whose two ends belong to different businesses; with --write it takes the lines that are no longer needed out of the
-- first list.
begin;
select plan(9);

-- Every key between two tables of a business that does not carry the business: its line, its two tables, how its columns pair.
create function pg_temp.open_links() returns table (link text, child text, parent text, pairs text) language sql stable as $catalogue$
  select format('%s.%s -> %s', t.relname, string_agg(x.attname, ',' order by k.place), p.relname), t.relname::text, p.relname::text,
         string_agg(format('a.%I = b.%I', x.attname, y.attname), ' and ' order by k.place)
    from pg_catalog.pg_constraint c
    join pg_catalog.pg_class t on t.oid = c.conrelid and t.relnamespace = 'public'::regnamespace
    join pg_catalog.pg_class p on p.oid = c.confrelid and p.relnamespace = 'public'::regnamespace
   cross join lateral unnest(c.conkey, c.confkey) with ordinality k(here, there, place)
    join pg_catalog.pg_attribute x on x.attrelid = t.oid and x.attnum = k.here
    join pg_catalog.pg_attribute y on y.attrelid = p.oid and y.attnum = k.there
   where c.contype = 'f' and c.conparentid = 0
     and 2 = (select count(*) from unnest(array[t.oid, p.oid]) side(id)
               where exists (select 1 from pg_catalog.pg_attribute w
                              where w.attrelid = side.id and w.attname = 'workspace_id' and not w.attisdropped))
   group by c.oid, t.relname, p.relname
  having not bool_or(x.attname = 'workspace_id' and y.attname = 'workspace_id')
$catalogue$;

-- What the functions and triggers that write these keys check, and the database does not.
create temp table listed as
select btrim(line) as link from regexp_split_to_table($links$
accessories.vat_rate_id -> vat_rates
accounting_connections.connected_by_member_id -> members
accounting_connections.issuer_site_id -> sites
accounting_deliveries.book_export_id -> book_exports
accounting_deliveries.connection_id -> accounting_connections
accounting_deliveries.issuer_site_id -> sites
accounting_deliveries.recorded_by_member_id -> members
accounting_export_profiles.issuer_site_id -> sites
accounting_maps.connection_id -> accounting_connections
asset_valuation_batches.created_by_member_id -> members
asset_valuation_batches.reviewed_by_member_id -> members
asset_valuation_batches.supersedes -> asset_valuation_batches
asset_valuation_rows.asset_id -> workspace_assets
asset_valuation_rows.batch_id -> asset_valuation_batches
bank_accounts.book_account_id -> book_accounts
bank_accounts.created_by_member_id -> members
bank_line_closures.line_id -> bank_statement_lines
bank_line_closures.payout_id -> provider_payouts
bank_line_customer_payments.line_id -> bank_statement_lines
bank_line_customer_payments.payment_ledger_id -> ledger_entries
bank_line_entries.category_id -> expense_categories
bank_line_entries.line_id -> bank_statement_lines
bank_line_entries.vat_rate_id -> vat_rates
bank_line_links.invoice_id -> invoices
bank_line_links.line_id -> bank_statement_lines
bank_line_links.payment_ledger_id -> ledger_entries
bank_line_links.refund_id -> credit_note_refunds
bank_line_pairs.credit_line_id -> bank_statement_lines
bank_line_pairs.debit_line_id -> bank_statement_lines
bank_line_payment_reversals.line_id -> bank_statement_lines
bank_line_payment_reversals.payment_ledger_id -> ledger_entries
bank_line_payment_reversals.reversal_ledger_id -> ledger_entries
bank_line_payments.line_id -> bank_statement_lines
bank_line_receipts.line_id -> bank_statement_lines
bank_line_receipts.payment_ledger_id -> ledger_entries
bank_line_recorded_parts.payment_ledger_id -> ledger_entries
bank_line_reopenings.closure_id -> bank_line_closures
bank_line_reopenings.line_id -> bank_statement_lines
bank_line_unlinks.line_id -> bank_statement_lines
bank_line_unlinks.link_id -> bank_line_links
bank_line_unmatches.invoice_id -> invoices
bank_line_unmatches.line_id -> bank_statement_lines
bank_line_unmatches.matched_by_member_id -> members
bank_line_unmatches.original_event_id -> events
bank_line_unmatches.payment_ledger_id -> ledger_entries
bank_line_unmatches.reversal_event_id -> events
bank_line_unreconciliations.line_id -> bank_statement_lines
bank_line_unreconciliations.reconciled_by_member_id -> members
bank_statement_lines.clarify_id -> bank_line_closures
bank_statement_lines.closure_id -> bank_line_closures
bank_statement_lines.invoice_id -> invoices
bank_statement_lines.matched_by_member_id -> members
bank_statement_lines.outgoing_payment_id -> outgoing_payments
bank_statement_lines.paired_line_id -> bank_statement_lines
bank_statement_lines.payment_ledger_id -> ledger_entries
bank_statement_lines.payout_id -> provider_payouts
bank_statement_lines.refund_id -> credit_note_refunds
bank_statement_lines.resembles_line_id -> bank_statement_lines
bank_statement_lines.reviewed_by_member_id -> members
bank_statement_lines.statement_id -> bank_statements
bank_statements.imported_by_member_id -> members
bi_cost_allocation_rules.purchase_line_id -> purchase_lines
billing_parties.member_id -> members
billing_party_links.auto_accept_by -> members
billing_party_links.requested_by -> members
billing_party_links.revoked_by -> members
billing_refusals.member_id -> members
book_accounts.issuer_site_id -> sites
book_exports.exported_by_member_id -> members
book_exports.profile_id -> accounting_export_profiles
book_mappings.account_id -> book_accounts
book_mappings.issuer_site_id -> sites
book_periods.closed_by_member_id -> members
book_periods.reopened_by_member_id -> members
book_profiles.issuer_site_id -> sites
charge_codes.vat_rate_id -> vat_rates
charging_stations.accessory_id -> accessories
charging_stations.seat_id -> seats
client_records.retention_policy_id -> retention_policies
conversations.created_by -> members
counter_cash_entries.purchase_document_id -> purchase_documents
counter_discount_approvals.approver_member_id -> members
counter_discount_approvals.asked_by_member_id -> members
counter_discount_approvals.item_id -> services
counter_discount_approvals.receipt_id -> counter_receipts
counter_payment_reversals.approved_by_member_id -> members
counter_payment_reversals.invoice_id -> invoices
counter_payment_reversals.payment_receipt_id -> counter_receipts
counter_payment_reversals.reversal_event_id -> events
counter_payment_reversals.reversal_receipt_id -> counter_receipts
counter_refunds.approved_by_member_id -> members
counter_second_person_approvals.approver_member_id -> members
counter_second_person_approvals.asked_by_member_id -> members
counter_second_person_approvals.receipt_id -> counter_receipts
counter_second_person_approvals.session_id -> counter_till_sessions
counter_till_sessions.difference_approved_by_member_id -> members
counter_tills.site_id -> sites
credit_note_refunds.event_id -> events
credit_note_refunds.invoice_id -> invoices
credit_note_refunds.ledger_id -> ledger_entries
credit_note_refunds.member_id -> members
credit_products.vat_rate_id -> vat_rates
customer_item_codes.item_id,unit -> item_units
customer_item_codes.item_id,variant_id -> item_variants
customer_order_payments.event_id -> events
customer_order_revisions.payment_term_profile_id -> payment_term_profiles
customer_quote_deposits.order_id -> customer_orders
customer_quote_deposits.payment_ledger_id -> ledger_entries
customer_quote_revisions.payment_term_profile_id -> payment_term_profiles
data_access_log.actor_member_id -> members
data_access_log.subject_member_id -> members
desks.office_id -> offices
document_exchange_rates.document_id -> purchase_documents
document_exchange_rates.recorded_by_member_id -> members
einvoice_deliveries.inbox_id -> einvoice_inbox
einvoice_inbox.decided_by -> members
einvoice_inbox.matched_event_id -> events
einvoice_inbox.supplier_id -> suppliers
event_decisions.event_id -> events
event_decisions.member_id -> members
events.actor_member_id -> members
events.reservation_id -> reservations
events.subject_member_id -> members
expense_occurrences.event_id -> events
expense_occurrences.member_id -> members
expense_occurrences.schedule_id -> expense_schedules
expense_repartitions.created_by -> members
expense_repartitions.event_id -> events
expense_repartitions.source_event_id -> events
expense_schedules.event_id -> events
expense_schedules.member_id -> members
expense_schedules.supplier_id -> suppliers
financial_command_receipts.actor_member_id -> members
freelance_projects.category_id -> service_categories
freelance_projects.vat_rate_id -> vat_rates
goods_again_credited.credit_invoice_id -> invoices
goods_delivery_line_codes.delivery_id,delivery_line_id -> goods_delivery_lines
goods_delivery_movements.movement_id -> stock_movements
guest_participations.site_id -> sites
guest_pass_offers.vat_rate_id -> vat_rates
guest_passes.invoice_id -> invoices
hmrc_submissions.declaration_id -> vat_declarations
interworkspace_changes.made_by -> members
invitations.member_id -> members
invoice_dunning_holds.invoice_id -> invoices
invoice_email_sends.invoice_id -> invoices
invoice_issue_notices.event_id -> events
invoice_issue_notices.invoice_id -> invoices
invoice_line_tracks.invoice_id -> invoices
invoice_link_deliveries.invoice_id -> invoices
invoice_match_payments.credit_ledger_id -> ledger_entries
invoice_match_payments.event_id -> events
invoice_match_payments.invoice_id -> invoices
invoice_match_payments.payment_ledger_id -> ledger_entries
invoice_matches.credit_ledger_id -> ledger_entries
invoice_matches.event_id -> events
invoice_matches.invoice_id -> invoices
invoice_matches.payment_ledger_id -> ledger_entries
invoice_matches.writeoff_event_id -> events
invoice_maturities.invoice_id -> invoices
invoice_originals.invoice_id -> invoices
invoice_reminders.invoice_id -> invoices
invoice_transmissions.invoice_id -> invoices
invoices.issuer_member_id -> members
invoices.member_id -> members
invoices.replaces_invoice_id -> invoices
invoices.settled_by_invoice_id -> invoices
item_codes.item_id,unit -> item_units
item_codes.item_id,variant_id -> item_variants
item_composition_parts.component_item_id,component_variant_id -> item_variants
item_composition_parts.composition_id -> item_compositions
item_compositions.item_id,variant_id -> item_variants
item_groups.default_purchase_vat_rate_id -> vat_rates
item_groups.vat_rate_id -> vat_rates
item_variant_values.value_id,dimension_id -> item_dimension_values
kiosk_devices.enrolled_by -> members
kiosk_devices.revoked_by -> members
lease_places.created_by -> members
lease_settlements.created_by -> members
lease_settlements.term_id -> lease_terms
lease_terms.created_by -> members
lease_terms.schedule_id -> expense_schedules
ledger_credit_moves.from_credit_id -> ledger_entries
ledger_credit_moves.reversal_ledger_id -> ledger_entries
ledger_credit_moves.to_credit_id -> ledger_entries
ledger_entries.event_id -> events
ledger_entries.member_id -> members
managed_identities.member_id -> members
member_absences.asked_by -> members
member_absences.event_id -> events
member_absences.member_id -> members
member_badges.member_id -> members
member_credit_uses.credit_id -> member_credits
member_credit_uses.reservation_id -> reservations
member_credits.counter_line_id -> counter_receipt_lines
member_credits.ledger_entry_id -> ledger_entries
member_credits.member_id -> members
member_credits.product_id -> credit_products
member_credits.vat_rate_id -> vat_rates
member_notes.conversation_id -> conversations
member_notes.from_member_id -> members
member_notes.to_member_id -> members
member_period_terms.invoice_id -> invoices
member_period_terms.member_id -> members
member_term_changes.event_id -> events
member_term_changes.member_id -> members
member_term_changes.requested_by -> members
members.home_site_id -> sites
members.joined_into -> members
members.payment_term_profile_id -> payment_term_profiles
members.plan_id -> plans
offices.level_id -> levels
packages.vat_rate_id -> vat_rates
party_links.auto_accept_by -> members
party_links.practitioner_id -> session_practitioners
party_links.supplier_id -> suppliers
payment_intents.ledger_entry_id -> ledger_entries
payment_intents.member_id -> members
payment_reconciliation_checks.intent_id -> payment_intents
plan_images.level_id -> levels
premises_leases.contract_document_id -> workspace_documents
premises_leases.created_by -> members
premises_leases.site_id -> sites
price_negotiations.event_id -> events
price_negotiations.member_id -> members
price_negotiations.proposed_by -> members
price_rule_fallbacks.desk_id -> desks
price_rule_fallbacks.office_id -> offices
price_rule_fallbacks.seat_id -> seats
price_rule_lines.desk_id -> desks
price_rule_lines.level_id -> levels
price_rule_lines.office_id -> offices
price_rule_lines.seat_id -> seats
privacy_data_stores.retention_policy_id -> retention_policies
project_entries.bill -> purchase_documents
project_entries.invoice -> standalone_invoice_drafts
project_entries.item,variant -> item_variants
project_entries.reservation -> reservations
purchase_commitment_matches.occurrence_id -> expense_occurrences
purchase_commitment_matches.original_match_id -> purchase_commitment_matches
purchase_commitment_matches.purchase_line_id -> purchase_lines
purchase_documents.approved_event_id -> events
purchase_documents.category_id -> expense_categories
purchase_documents.purchase_order_id -> purchase_orders
purchase_documents.source_bank_line_id -> bank_statement_lines
purchase_lines.service_id -> services
purchase_obligations.legacy_member_credit_id -> ledger_entries
purchase_order_lines.order_id -> purchase_orders
purchase_order_lines.service_id -> services
purchase_order_lines.vat_rate_id -> vat_rates
purchase_order_receipt_lines.order_line_id -> purchase_order_lines
purchase_order_receipt_lines.receipt_id -> purchase_order_receipts
purchase_order_receipts.order_id -> purchase_orders
purchase_order_sends.order_id -> purchase_orders
purchase_orders.supplier_id -> suppliers
purchase_settlement_allocations.invoice_id -> invoices
purchase_settlement_allocations.ledger_entry_id -> ledger_entries
purchase_settlement_allocations.original_allocation_id -> purchase_settlement_allocations
purchase_supplier_refunds.line_id -> bank_statement_lines
quota_extensions.counter_line_id -> counter_receipt_lines
quota_extensions.event_id -> events
quota_extensions.member_id -> members
record_joinings.goes_id -> members
record_joinings.joined_by -> members
record_joinings.separated_by -> members
record_joinings.stays_id -> members
reminder_attempts.intent_id -> reminder_intents
reminder_email_sends.intent_id -> reminder_intents
reminder_email_sends.invoice_id -> invoices
reminder_intents.invoice_id -> invoices
reminder_intents.reminder_id -> invoice_reminders
reservation_charges.invoice_id -> invoices
reservation_charges.price_line_id -> price_rule_lines
reservation_charges.rental_id -> room_rentals
reservation_charges.reservation_id -> reservations
reservation_origins.member_id -> members
reservation_origins.reservation_id -> reservations
reservation_requests.member_id -> members
reservation_requests.reservation_id -> reservations
reservation_target_history.reservation_id -> reservations
reservations.desk_id -> desks
reservations.level_id -> levels
reservations.member_id -> members
reservations.office_id -> offices
reservations.seat_id -> seats
resource_favorites.member_id -> members
resource_ratings.member_id -> members
retention_holds.issuer_site_id -> sites
retention_holds.retention_policy_id -> retention_policies
rights_requests.member_id -> members
room_rental_audience.member_id -> members
room_rental_audience.plan_id -> plans
room_rental_audience.rental_id -> room_rentals
room_rental_audience.role_id -> workspace_roles
room_rental_fees.member_id -> members
room_rental_fees.plan_id -> plans
room_rental_fees.rental_id -> room_rentals
room_rental_fees.role_id -> workspace_roles
room_rentals.document_id -> workspace_documents
room_rentals.office_id -> offices
room_rentals.supplier_id -> suppliers
sample_data_records.batch_id -> sample_data_batches
seat_accessories.accessory_id -> accessories
seat_accessories.seat_id -> seats
seats.desk_id -> desks
service_fulfilment_invoice_links.invoice_id -> invoices
services.category_id -> service_categories
services.default_purchase_vat_rate_id -> vat_rates
session_entitlement_uses.reservation_id -> reservations
session_join_requests.event_id -> events
session_notice_attempts.delivery_id -> session_notice_deliveries
session_notice_deliveries.notice_id -> session_notices
session_room_hire_charges.service_id -> services
session_room_hires.price_line_id -> price_rule_lines
session_room_hires.service_id -> services
session_room_reservations.event_id -> events
session_rooms.seat_id -> seats
space_rental_fees.level_id -> levels
space_rental_fees.office_id -> offices
standalone_invoice_drafts.deposit_order_id -> customer_orders
standalone_invoice_drafts.deposit_quote_id -> customer_quotes
standalone_invoice_drafts.origin_order_id -> customer_orders
standalone_invoice_drafts.origin_quote_id -> customer_quotes
standalone_invoice_drafts.payment_term_profile_id -> payment_term_profiles
stock_balances.item_id,variant_id -> item_variants
stock_lots.item_id,variant_id -> item_variants
stock_lots.receipt_line_id -> purchase_order_receipt_lines
stock_movement_units.movement_id -> stock_movements
stock_movements.composition_id -> item_compositions
stock_movements.item_id,variant_id -> item_variants
stock_receipt_allocations.item_id,variant_id -> item_variants
stock_receipt_allocations.movement_id -> stock_movements
stock_receipt_allocations.order_line_id -> purchase_order_lines
stock_receipt_allocations.receipt_id -> purchase_order_receipts
stock_receipt_allocations.receipt_line_id -> purchase_order_receipt_lines
stock_reorder_points.item_id,variant_id -> item_variants
stock_transfer_lines.item_id,variant_id -> item_variants
supplier_bank_revisions.changed_by -> members
supplier_bank_revisions.supplier_id -> suppliers
supplier_contacts.role_id -> supplier_contact_roles
supplier_contacts.supplier_id -> suppliers
supplier_item_mappings.item_id,purchase_unit -> item_units
supplier_item_mappings.item_id,variant_id -> item_variants
supplier_review_candidates.resolved_by -> members
supplier_review_candidates.resolved_supplier_id -> suppliers
suppliers.created_by -> members
suppliers.payment_term_profile_id -> payment_term_profiles
take_on_row_remarks.row_id -> take_on_rows
tax_exemption_certificates.member_id -> members
till_layouts.till_id -> counter_tills
till_terminal_codes.created_by -> members
till_terminal_leases.member_id -> members
till_terminal_leases.terminal_id -> till_terminals
till_terminals.approved_by -> members
till_terminals.code_id -> till_terminal_codes
till_terminals.revoked_by -> members
usage_records.corrected_event_id -> events
usage_records.member_id -> members
usage_records.reservation_id -> reservations
vat_rates.supersedes_id -> vat_rates
vat_return_entries.declaration_id -> vat_declarations
verifactu_records.invoice_id -> invoices
workspace_application_messages.event_id -> events
workspace_applications.event_id -> events
workspace_assets.created_by_member_id -> members
workspace_assets.custodian_member_id -> members
workspace_assets.decided_by_member_id -> members
workspace_assets.purchase_line_id -> purchase_lines
workspace_field_labels.definition_id -> workspace_field_definitions
workspace_field_option_labels.option_id -> workspace_field_options
workspace_field_options.definition_id -> workspace_field_definitions
workspace_field_retention_holds.definition_id -> workspace_field_definitions
workspace_field_value_options.option_id -> workspace_field_options
workspace_field_value_options.value_id -> workspace_field_values
workspace_field_values.definition_id -> workspace_field_definitions
workspace_field_values.member_id -> members
workspace_role_members.member_id -> members
workspace_role_members.role_id -> workspace_roles
$links$, '\n') line where btrim(line) <> '';

-- Keys that join two businesses on purpose, each with its reason.
create temp table between_businesses as
select btrim(split_part(line, ':', 1)) as link, btrim(substr(line, strpos(line, ':') + 1)) as reason
  from regexp_split_to_table($between$
billing_party_link_codes.link_id -> billing_party_links: the code is the seller's, the link it opened belongs to the business that used it
billing_party_link_codes.party_link_id -> party_links: the code is the one business's, the link it opened belongs to the business that used it
billing_party_link_decisions.link_id -> billing_party_links: the decision is that of the business the link asks
interworkspace_changes.agreed_by -> members: the change belongs to the side that made it, the other side agrees
interworkspace_changes.answered_by -> members: the change belongs to the side that made it, the other side answers
interworkspace_changes.order_id -> interworkspace_orders: the order belongs to the seller, a change of the buyer to the buyer
interworkspace_deliveries.order_id -> interworkspace_orders: the order belongs to the seller, what was delivered is kept by the buyer
interworkspace_orders.answered_by -> members: the order belongs to the seller, the buyer may be the one who answers
interworkspace_orders.proposed_by -> members: the order belongs to the seller, the buyer may be the one who proposes
interworkspace_orders.purchase_order_id -> purchase_orders: the order belongs to the seller, its purchase order to the buyer
party_link_decisions.link_id -> party_links: the decision is that of the business the link asks
$between$, '\n') line where btrim(line) <> '';

-- The keys that stand on neither list.
create function pg_temp.unlisted() returns setof text language sql stable as $$
  select link from pg_temp.open_links() except (select link from listed union select link from between_businesses) order by 1
$$;
-- The lines of either list that no key needs.
create function pg_temp.needless() returns setof text language sql stable as $$
  (select link from listed union select link from between_businesses) except select link from pg_temp.open_links() order by 1
$$;

select is_empty('select * from pg_temp.unlisted()', 'a key between two tables of a business carries workspace_id, or its line says why not');
select is_empty('select * from pg_temp.needless()', 'a line whose key is gone or carries workspace_id by now is taken out');
select is((select count(*)::int from listed), 377, 'the first list only gets shorter: its number goes down with it, never up');
select is_empty('select link from (select link from listed union all select link from between_businesses) l group by link having count(*) > 1',
                'no key stands on the lists twice');
select is_empty('select link from between_businesses where length(reason) < 20', 'a key between two businesses says its reason');

-- The rule can fail: a key without the business is named, the same key with it is not, and neither is one to the business itself.
create table public.link_added_on_purpose (
  workspace_id uuid references public.workspaces (id), member_id uuid references public.members (id));
select results_eq('select * from pg_temp.unlisted()', array['link_added_on_purpose.member_id -> members'], 'a key added without its business is named');
alter table public.link_added_on_purpose drop constraint link_added_on_purpose_member_id_fkey,
  add foreign key (workspace_id, member_id) references public.members (workspace_id, id);
select is_empty('select * from pg_temp.unlisted()', 'the same key with the business is not');
insert into listed values ('link_added_on_purpose.member_id -> members');
select results_eq('select * from pg_temp.needless()', array['link_added_on_purpose.member_id -> members'], 'a line for a key that carries its business is named');
drop table public.link_added_on_purpose;
select results_eq('select * from pg_temp.needless()', array['link_added_on_purpose.member_id -> members'], 'and so is one for a key that is gone');

select * from finish();
rollback;
