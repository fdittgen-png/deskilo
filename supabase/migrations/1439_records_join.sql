-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Two records of the same person or company are joined: one stays, the other keeps its number and its documents and is
-- offered nowhere any more. No issued document changes.
--
--   * member_column_decisions says for every column that refers to a member whether it stays, moves or stops the joining.
--     It stands in the database because the functions below follow it: a column decided here needs no second change there,
--     and a list beside the functions could say something they do not do. A later migration that adds such a column adds its row.
--   * records_join_preview_v1 shows both records and what would happen, records_join_v1 does it, records_separate_v1 takes it
--     back as long as nothing that moved was used.
--   * member_records says which records belong to one person. Whoever adds up a person's documents asks it.
--
-- An app of the last release calls none of this; a joined record is missing from its lists.

-- ── 1. the list ──────────────────────────────────────────────────────────────────────────────────────────────────────

-- What happens to each column that refers to a member. A name with -> is a key inside a json column. In a condition, t is the
-- row, $1 the record that goes and $2 the one that stays.
create table public.member_column_decisions (
  table_name text not null check (table_name ~ '^[a-z_][a-z0-9_]*$'),
  column_name text not null check (column_name ~ '^[a-z_][a-z0-9_]*(->[a-z_]+)?$'),
  decision text not null check (decision in ('stays', 'moves', 'stops')),
  reason text not null check (btrim(reason) <> ''),
  kind text,
  moves_when text,
  stops_when text,
  stops_for text,
  stops_side text check (stops_side in ('goes', 'either')),
  new_row_when text default 'false',
  primary key (table_name, column_name),
  check ((decision = 'moves') = (moves_when is not null and kind is not null)),
  check ((stops_when is null) = (stops_for is null) and (stops_when is null) = (stops_side is null)),
  check (decision <> 'stops' or stops_when is not null)
);
select public.ensure_system_columns('member_column_decisions');
select public.ensure_table_guards('public.member_column_decisions');
comment on table public.member_column_decisions is
  'Every column that refers to a member, and what joining two records does with it: it stays, moves or stops the joining. '
  'Those with a foreign key to members were read from the catalog. Those without one were found by their name, a uuid that ends '
  'in member or member_id, and by reading the functions that compare a column or a json key with members.id. The database test '
  'looks for all three: the key, that ending, and any name a decided column without a key has already. '
  'new_row_when says when a new row may still name a joined record: null always, since it is written for a document, an agreement or '
  'an act that is there already, false never, else a condition on the row t. Every column with a value has the trigger member_not_joined.';

-- A name that ends in ! takes no new row for a joined record; one without it takes every row.
-- BEGIN MEMBER COLUMN ROWS (a new column that refers to a member is appended by its migration, which then calls member_column_guards_set)
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'says who did it, not whose it is' from regexp_split_to_table('accounting_connections.connected_by_member_id accounting_deliveries.recorded_by_member_id asset_valuation_batches.created_by_member_id
asset_valuation_batches.reviewed_by_member_id bank_accounts.created_by_member_id bank_line_closures.actor_member_id
bank_line_customer_payments.actor_member_id bank_line_entries.actor_member_id bank_line_links.actor_member_id bank_line_pairs.actor_member_id
bank_line_payment_reversals.actor_member_id bank_line_payments.actor_member_id bank_line_receipts.actor_member_id bank_line_reopenings.actor_member_id
bank_line_unlinks.actor_member_id bank_line_unmatches.actor_member_id bank_line_unmatches.matched_by_member_id
bank_line_unreconciliations.actor_member_id bank_line_unreconciliations.reconciled_by_member_id bank_statement_lines.matched_by_member_id
bank_statement_lines.reviewed_by_member_id bank_statements.imported_by_member_id bi_cost_allocation_rules.author_member_id
billing_party_link_codes.created_by billing_party_link_codes.revoked_by billing_party_link_decisions.decided_by
billing_party_link_decisions.revoked_by billing_party_links.auto_accept_by billing_party_links.requested_by billing_party_links.revoked_by book_exports.exported_by_member_id
book_periods.closed_by_member_id book_periods.reopened_by_member_id capability_states.changed_by_member_id
client_record_assignments.assigned_by_member_id client_record_assignments.ended_by_member_id client_record_consents.recorded_by_member_id
client_record_disposals.disposed_by_member_id client_record_exports.exported_by_member_id client_record_holds.placed_by_member_id
client_record_holds.released_by_member_id client_record_note_revisions.author_member_id client_record_note_revisions.written_by_member_id
client_record_reads.reader_member_id client_records.author_member_id conversations.created_by counter_cash_entries.approved_by_member_id
counter_cash_entries.recorded_by_member_id counter_day_closes.closed_by_member_id counter_discount_approvals.approver_member_id
counter_discount_approvals.asked_by_member_id counter_evidence.recorded_by_member_id counter_exemptions.granted_by_member_id
counter_fiscal_exports.exported_by_member_id counter_offline_sales.synced_by_member_id counter_payment_reversals.actor_member_id
counter_payment_reversals.approved_by_member_id counter_receipt_copies.actor_member_id counter_receipts.created_by_member_id
counter_receipts.finalized_by_member_id counter_refunds.approved_by_member_id counter_refunds.refunded_by_member_id
counter_second_person_approvals.approver_member_id counter_second_person_approvals.asked_by_member_id counter_tenders.recorded_by_member_id
counter_tenders.resolved_by_member_id counter_till_sessions.closed_by_member_id counter_till_sessions.difference_approved_by_member_id
counter_till_sessions.opened_by_member_id counter_tse_connections.connected_by_member_id counter_tse_reopenings.decided_by_member_id
customer_order_invoicings.invoiced_by_member_id customer_order_revisions.confirmed_by_member_id customer_orders.cancelled_by_member_id
customer_orders.closed_by_member_id customer_quote_conversions.converted_by_member_id customer_quote_decisions.recorded_by_member_id
customer_quote_deposits.asked_by_member_id customer_quote_revisions.sent_by_member_id data_access_log.actor_member_id
document_exchange_rates.recorded_by_member_id einvoice_inbox.decided_by employee_bank_revisions.changed_by employment_terms.changed_by
events.actor_member_id expense_repartitions.created_by expense_schedules.ended_by_member_id financial_command_receipts.actor_member_id
goods_deliveries.delivered_by_member_id goods_deliveries.tracked_by_member_id guest_passes.revoked_by guest_passes.sold_by
interworkspace_changes.agreed_by interworkspace_changes.answered_by interworkspace_changes.made_by
interworkspace_orders.answered_by interworkspace_orders.proposed_by invoice_email_sends.actor_member_id invoice_email_sends.resolved_by_member_id
invoice_match_history.actor_member_id item_group_history.changed_by_member_id kiosk_devices.enrolled_by kiosk_devices.revoked_by
lease_settlements.created_by lease_terms.created_by ledger_credit_moves.actor_member_id member_absences.asked_by member_term_changes.requested_by
outgoing_payments.actor_member_id party_link_decisions.decided_by party_link_decisions.revoked_by party_links.auto_accept_by party_links.hours_shared_by party_links.requested_by
party_links.revoked_by premises_leases.created_by premises_leases.terminated_by_member_id price_negotiations.proposed_by
purchase_commitment_matches.actor_member_id purchase_documents.decided_by_member_id purchase_documents.submitted_by_member_id
purchase_documents.submitter_member_id purchase_obligations.released_by_member_id purchase_order_receipts.actor_member_id
purchase_order_sends.actor_member_id purchase_order_sends.resolved_by_member_id purchase_orders.created_by_member_id
purchase_settlement_allocations.actor_member_id purchase_sources.linked_by purchase_supplier_refunds.actor_member_id record_joinings.joined_by
record_joinings.separated_by reminder_email_sends.actor_member_id reminder_email_sends.resolved_by_member_id
service_fulfilment_invoice_links.linked_by_member_id service_fulfilment_transitions.actor_member_id session_bookings.cancelled_by
session_bookings.checked_in_by session_deposits.reconciled_by session_enrolments.cancelled_by session_entitlement_freezes.frozen_by_member_id
session_entitlement_uses.given_back_by_member_id session_entitlements.credit_by_member_id session_entitlements.granted_by_member_id
session_fee_statements.confirmed_by session_join_requests.decided_by session_join_requests.requested_by session_place_purchases.reconciled_by
session_practitioner_accounts.linked_by session_practitioner_billing_customers.linked_by_member_id session_room_reservations.cancelled_by
session_room_reservations.moved_by session_room_reservations.reserved_by session_subscription_changes.changed_by_member_id
session_subscriptions.credit_by_member_id session_subscriptions.opened_by_member_id session_teacher_placements.placed_by
session_withdrawal_steps.by_member_id stock_counts.author_member_id stock_counts.decided_by_member_id stock_movements.actor_member_id
stock_repacks.made_by stock_returns.actor_member_id stock_tags.bound_by_member_id stock_tags.retired_by_member_id stock_transfers.loaded_by
supplier_bank_revisions.changed_by supplier_review_candidates.resolved_by suppliers.created_by till_terminal_codes.created_by
till_terminals.approved_by till_terminals.revoked_by workspace_assets.created_by_member_id workspace_assets.decided_by_member_id', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'issued, booked or paid with this record: it is shown with the record that stays and never rewritten' from regexp_split_to_table('bank_line_customer_payments.member_id! bank_line_payment_reversals.member_id bank_line_receipts.member_id credit_note_refunds.member_id expense_occurrences.member_id freelance_projects.customer! freelance_projects.lead!
invoices.issuer_member_id ledger_credit_moves.from_member_id ledger_credit_moves.to_member_id! outgoing_payments.payee_member_id premises_leases.responsible_member_id! project_entries.worker! purchase_obligations.creditor_member_id session_fee_lines.member_id tax_exemption_certificates.member_id!', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'belongs to the record itself: details, limits, choices or an access, and an access never passes to the other' from regexp_split_to_table('billing_access_grants.financial_subject_id! billing_parties.member_id billing_party_links.member_id! billing_refusals.member_id
class_teacher_opt_ins.member_id! invitations.member_id! managed_identities.member_id member_absences.member_id! member_badges.member_id!
member_credits.member_id! member_period_terms.member_id member_preference_overrides.member_id! member_public_contact.member_id!
member_term_changes.member_id! price_negotiations.member_id! push_endpoints.member_id! quota_extensions.member_id! resource_favorites.member_id!
resource_ratings.member_id! room_rental_audience.member_id! room_rental_fees.member_id! sales_policy_overrides.member_id! session_notice_choices.member_id!
session_notice_deliveries.member_id session_notices.member_id till_terminal_leases.member_id!', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'written about or by this person at that time: it stays with the record, and both are read, exported and erased' from regexp_split_to_table('client_record_assignments.assignee_member_id! client_record_assignments.member_id! client_record_disposals.member_id
client_record_exports.member_id client_record_reads.member_id conversation_participants.member_id!
data_access_log.subject_member_id member_notes.from_member_id! member_notes.to_member_id! rights_requests.member_id!', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'written when it happened: what is past keeps the record it was written with' from regexp_split_to_table('event_decisions.member_id events.payload->member_id guest_passes.member_id! reservation_origins.member_id reservation_requests.member_id!
take_on_rows.counter_id take_on_rows.former_id take_on_rows.record_id workspace_assets.custodian_member_id! command_request.outcome->member_id', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'says which records were joined' from regexp_split_to_table('members.joined_into record_joinings.goes_id record_joinings.stays_id', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason)
select split_part(c, '.', 1), rtrim(split_part(c, '.', 2), '!'), 'stays', case when c like '%!' then 'false' end, 'somebody said the two are not the same; joining them later does not unsay it for others' from regexp_split_to_table('people_told_apart.one_id people_told_apart.other_id', '\s+') c;
insert into public.member_column_decisions (table_name, column_name, decision, kind, moves_when, reason, stops_when, stops_for, stops_side) values
('session_bookings', 'member_id', 'moves', 'bookings',
 't.state in (''booked'', ''waiting'', ''offered'', ''held'') and exists (select 1 from public.sessions s where s.id = t.session_id and s.starts_at > now())',
 'a class that lies ahead is attended by the person who stays; one that was attended keeps who came', 'exists (select 1 from public.session_bookings o where o.session_id = t.session_id and o.member_id = $2 and o.state <> ''cancelled'') and exists (select 1 from public.sessions s where s.id = t.session_id and s.starts_at > now()) and t.state <> ''cancelled''', 'both_booked', 'goes'),
('session_enrolments', 'member_id', 'moves', 'courses',
 't.state = ''active'' and exists (select 1 from public.session_bookings b join public.sessions s on s.id = b.session_id where b.enrolment_id = t.id and s.starts_at > now())',
 'a course with classes ahead goes on with the person who stays', null, null, null),
('session_entitlements', 'member_id', 'moves', 'passes',
 't.state in (''pending'', ''active'') and coalesce(t.sessions_left, 1) > 0 and coalesce(t.valid_until, ''infinity''::date) >= public.workspace_today(t.workspace_id)',
 'a pass with sessions left is used by the person who stays; what was used of it stays noted on the pass', null, null, null),
('session_subscriptions', 'member_id', 'moves', 'subscriptions',
 't.state <> ''cancelled'' and coalesce(t.end_date, ''infinity''::date) >= public.workspace_today(t.workspace_id)',
 'a subscription that runs goes on with the person who stays', null, null, null),
('standalone_invoice_drafts', 'subject_member_id', 'moves', 'drafts',
 't.status = ''draft''',
 'a draft is no document yet and is issued to the record that stays', 't.status = ''draft'' and (t.origin_order_id is not null or t.origin_quote_id is not null or t.deposit_quote_id is not null)', 'order_open', 'goes'),
('customer_quotes', 'subject_member_id', 'moves', 'quote_drafts',
 't.status = ''draft''',
 'a quote that was not sent is no document yet; one that was sent or accepted is an offer to this customer, and only they can take it', 't.status in (''sent'', ''accepted'')', 'quote_open', 'goes'),
('customer_orders', 'subject_member_id', 'moves', 'order_drafts',
 't.status = ''draft''',
 'an order that was not confirmed is no document yet; a confirmed one is an agreement with this customer, frozen with their name, and is delivered and invoiced to them first', 't.status = ''confirmed'' and t.closed_at is null', 'order_open', 'goes'),
('customer_contacts', 'member_id', 'moves', 'contacts',
 't.retired_at is null and not exists (select 1 from public.customer_contacts o where o.member_id = $2 and o.retired_at is null and lower(btrim(o.name)) = lower(btrim(t.name)) and lower(coalesce(o.email, '''')) = lower(coalesce(t.email, '''')))',
 'the people to reach go with the customer; one both records have stays, the other record has it already', null, null, null),
('customer_addresses', 'member_id', 'moves', 'addresses',
 't.archived_at is null and not exists (select 1 from public.customer_addresses o where o.member_id = $2 and o.archived_at is null and lower(btrim(o.street)) = lower(btrim(t.street)) and o.postal_code = t.postal_code and lower(o.recipient) = lower(t.recipient))',
 'a delivery address is for what is delivered next; documents hold a copy of theirs', null, null, null),
('customer_item_codes', 'customer_id', 'moves', 'item_codes',
 't.active and not exists (select 1 from public.customer_item_codes o where o.customer_id = $2 and o.kind = t.kind and o.code = t.code)',
 'the customer goes on ordering by their own codes', null, null, null);
-- Whether something is agreed on the booking [p_reservation]: a charge, a credit or pass that pays for it, an hour written to a
-- project, or a place rented by an agreement. It was written for the record that booked, and moving the booking alone would part
-- them. Joining and separating both ask it.
create or replace function public.reservation_agreed(p_reservation uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.reservations r where r.id = p_reservation and r.rented)
      or exists (select 1 from public.reservation_charges c where c.reservation_id = p_reservation and c.reversed_at is null)
      or exists (select 1 from public.member_credit_uses u where u.reservation_id = p_reservation and u.released_at is null)
      or exists (select 1 from public.session_entitlement_uses u where u.reservation_id = p_reservation)
      or exists (select 1 from public.project_entries p where p.reservation = p_reservation)
$fn$;
revoke execute on function public.reservation_agreed(uuid) from public, anon, authenticated;

-- A place booked ahead moves while nothing is agreed on it. Whether the one that stays could hold it is tried by the plan.
insert into public.member_column_decisions (table_name, column_name, decision, kind, moves_when, reason, stops_when, stops_for, stops_side)
select 'reservations', 'member_id', 'moves', 'places', 't.status = ''reserved'' and t.starts_at > now() and not ' || fixed,
       'a place booked ahead is used by the person who stays; one with an agreement on it, or that the one who stays could not book, is moved or cancelled first',
       't.status in (''reserved'', ''checked_in'') and t.ends_at > now() and (t.status = ''checked_in'' or t.starts_at <= now() or ' || fixed || ')',
       'place_booked', 'goes'
  from (select 'public.reservation_agreed(t.id)' as fixed) x;
insert into public.member_column_decisions (table_name, column_name, decision, stops_side, stops_when, stops_for, reason) values
('session_practitioners', 'member_id', 'stops', 'either', 'true', 'teaches', 'whoever teaches here has engagements and fees written for that record'),
('session_practitioner_accounts', 'member_id', 'stops', 'either', 'true', 'teaches', 'the account of a teacher opens their own classes'),
('session_practitioner_engagement_members', 'member_id', 'stops', 'either', 'true', 'teaches', 'the agreement of a teacher names the record it was signed for'),
('session_practitioner_billing_customers', 'member_id', 'stops', 'either', 'true', 'teaches', 'a teacher is invoiced as this customer'),
('member_employment', 'member_id', 'stops', 'either', 'true', 'works_here', 'employment belongs to the record it was agreed with'),
('employment_terms', 'member_id', 'stops', 'either', 'true', 'works_here', 'the terms of employment are kept as they were agreed'),
('employee_bank_revisions', 'member_id', 'stops', 'either', 'true', 'works_here', 'wages are paid to the account of this record'),
('workspace_role_members', 'member_id', 'stops', 'goes', 'true', 'works_here', 'a role is never handed on by joining'),
('class_guest_keys', 'member_id', 'stops', 'goes', 'true', 'login_goes', 'a guest books with an account of their own, which stays with its record'),
('reservation_charges', 'member_id', 'stops', 'goes', 't.invoice_id is null and t.reversed_at is null and t.ledger_charge_id is not null', 'unbilled', 'a charge no invoice has taken would be left without a customer'),
('session_join_requests', 'member_id', 'stops', 'goes', 't.state = ''requested''', 'decision_open', 'a request somebody waits for names this record'),
('client_records', 'member_id', 'stops', 'either', 'exists (select 1 from public.client_record_holds h where h.record_id = t.id and h.released_at is null)', 'legal_hold', 'a record that is held is not touched; the others stay with the person they were written about'),
('workspace_field_values', 'member_id', 'stops', 'either', 't.held_until > now()', 'legal_hold', 'an answer that is held is not touched; the others stay with their record');
-- Those where a new row is right only for what the joined record has already: a correction, a payment, an entry of the books.
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('invoices', 'member_id', 'stays', 't.credit_of_invoice_id is not null or t.replaces_invoice_id is not null or t.kind = ''settlement'' or exists (select 1 from public.session_deposits d join public.invoices i on i.id = d.invoice_id where i.member_id = t.member_id and t.lines #>> ''{0,commercial,line_id}'' = md5(''session_deposit_indemnity:'' || d.id)::uuid::text)',
 'an issued document is never rewritten; its credit note, its replacement, the settlement of several and what is kept of a deposit name the same customer'),
('ledger_entries', 'member_id', 'stays', 't.kind = ''credit'' or t.category not in (''subscription'', ''overage'', ''service'', ''package'')',
 'an entry of the books is never rewritten; payments, refunds and corrections follow the entry they belong to, something newly sold does not'),
('counter_receipts', 'financial_subject_id', 'stays', 't.kind <> ''sale''',
 'a receipt is never rewritten; its correction and a payment of an invoice name the same customer'),
('purchase_documents', 'payer_member_id', 'stays', 't.original_document_id is not null', 'what somebody paid for the business is owed to the record that paid; a correction follows its document'),
('expense_schedules', 'member_id', 'stays', 't.contract_id is not null', 'what is paid regularly names the record it was agreed with; a new version of a contract follows the contract'),
('session_room_hires', 'holder_member_id', 'stays', 'exists (select 1 from public.session_room_hires h where h.reservation_id = t.reservation_id and h.holder_member_id = t.holder_member_id)', 'the terms a room was hired on name who hired it; a correction follows the reservation'),
('usage_records', 'member_id', 'stays', 't.reservation_id is not null', 'a visit is counted for the record that booked it'),
('client_record_consents', 'member_id', 'stays', 't.decision = ''withdrawn''', 'a consent stays with the record it was given for, where it can still be withdrawn; both are read, exported and erased'),
('client_record_note_revisions', 'member_id', 'stays', 't.corrects_revision is not null', 'a note stays with the person it was written about, where it can still be corrected; both are read, exported and erased');
insert into public.member_column_decisions (table_name, column_name, decision, stops_side, stops_when, stops_for, new_row_when, reason) values
('payment_intents', 'member_id', 'stops', 'goes', 't.status = ''created''', 'payment_open', 'cardinality(t.claimed_invoice_ids) > 0', 'a payment under way ends at the record that started it; one for an invoice that is there is still taken'),
('events', 'subject_member_id', 'stops', 'goes', 't.status = ''pending''', 'decision_open',
 't.status <> ''pending'' or t.type = ''payment'' or t.reservation_id is not null or t.payload ?| array[''invoice_id'', ''record_id'', ''reservation_id'']',
 'a decision somebody waits for names this record; one about a document, a payment or a visit of before can still be asked'),
('service_fulfilments', 'subject_member_id', 'stops', 'goes', 't.state in (''ordered'', ''started'')', 'order_open', 't.source_kind = ''invoice''', 'a service that is under way names the customer of its document'),
('session_room_hires', 'customer_member_id', 'stops', 'goes', 't.superseded_at is null and t.ends_at > now()', 'hire_open', 'exists (select 1 from public.session_room_hires h where h.reservation_id = t.reservation_id and h.customer_member_id = t.customer_member_id)', 'a hired room that lies ahead is invoiced to this record'),
('session_room_hire_charges', 'customer_member_id', 'stops', 'goes', 't.invoice_id is null', 'unbilled', null, 'a charge no invoice has taken would be left without a customer; one for a hire of before is still written');
-- END MEMBER COLUMN ROWS

-- ── 2. the joined record ─────────────────────────────────────────────────────────────────────────────────────────────

-- audience: all row readers
alter table public.members add column joined_into uuid references public.members (id);
comment on column public.members.joined_into is 'The record this one was joined into; null for a record of its own.';
create index members_joined_into_idx on public.members (joined_into) where joined_into is not null;

-- One joining: which record went into which, by whom, and what moved with the values to put back.
create table public.record_joinings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  stays_id uuid not null references public.members (id) on delete cascade,
  goes_id uuid not null references public.members (id) on delete cascade,
  joined_by uuid references public.members (id) on delete set null,
  joined_at timestamptz not null default now(),
  moved jsonb not null default '[]'::jsonb check (jsonb_typeof(moved) = 'array'),
  separated_by uuid references public.members (id) on delete set null,
  separated_at timestamptz,
  check (stays_id <> goes_id)
);
create unique index record_joinings_open_idx on public.record_joinings (goes_id) where separated_at is null;
create index record_joinings_stays_idx on public.record_joinings (stays_id);
select public.ensure_system_columns('record_joinings');
select public.ensure_table_guards('public.record_joinings', array['manageMembers'], null);
comment on table public.record_joinings is
  'Two records of one person or company that were joined: which stays, who did it, when, and the rows that moved.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('record_joinings', null);
-- END EXPORT TABLE ROWS

-- The records of the person or company behind [p_member]: the record itself and all that were joined into it.
create or replace function public.member_records(p_member uuid)
returns uuid[] language sql stable security definer set search_path = public as $fn$
  with recursive r as (
    select p_member as id
    union select m.id from r join public.members m on m.joined_into = r.id)
  select array_agg(id order by id = p_member desc, id) from r where id is not null
$fn$;
revoke execute on function public.member_records(uuid) from public, anon, authenticated;

-- A joined record changes only by being separated or erased: it gets no login, no membership, no role and no plan.
create or replace function public.members_joined_frozen()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if new.joined_into is distinct from old.joined_into
     and coalesce(current_setting('deskilo.records_joining', true), '') <> 'on' then
    raise exception 'records are joined and separated by their own commands' using errcode = 'DKU22';
  end if;
  if old.joined_into is not null and new.joined_into is not null
     and ((new.user_id is not null and old.user_id is null) or (new.status <> old.status and new.status <> 'exited')
          or (new.plan_id is not null and new.plan_id is distinct from old.plan_id)
          or (new.is_admin and not old.is_admin) or (new.is_owner and not old.is_owner)) then
    raise exception 'this record was joined with another' using errcode = 'DKU22', detail = '{"reasons": ["joined"]}';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.members_joined_frozen() from public, anon, authenticated;
create trigger members_joined_frozen before update on public.members
  for each row execute function public.members_joined_frozen();

-- Refuses a new row, or one handed over, that names a joined record in the column the trigger was made for, unless the list lets
-- it through. The lock is the one the foreign key takes: it waits for a joining under way and reads the record as it is
-- afterwards, where the foreign key alone would only see that the record is still there.
create or replace function public.member_not_joined()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
  v_into uuid;
  v_when text;
  v_fine boolean;
begin
  if v_member is null then return new; end if;
  if tg_op = 'UPDATE' then
    if v_member is not distinct from (to_jsonb(old) ->> tg_argv[0])::uuid then return new; end if;
  end if;
  -- joining and separating hand rows over themselves
  if coalesce(current_setting('deskilo.records_joining', true), '') = 'on' then return new; end if;
  select m.joined_into into v_into from public.members m where m.id = v_member for key share;
  if v_into is null then return new; end if;
  select d.new_row_when into v_when from public.member_column_decisions d where d.table_name = tg_table_name and d.column_name = tg_argv[0];
  execute format('select (%s) from (select ($1).*) t', coalesce(v_when, 'true')) into v_fine using new;
  if v_fine is not true then
    raise exception 'this record was joined with another' using errcode = 'DKU22', detail = '{"reasons": ["joined"]}';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.member_not_joined() from public, anon, authenticated;

-- Gives every column of the list that asks for it the trigger member_not_joined, and takes it from the others. A migration that
-- adds a column to the list calls it once.
create or replace function public.member_column_guards_set()
returns void language plpgsql security definer set search_path = public as $fn$
declare
  d public.member_column_decisions;
begin
  for d in select * from public.member_column_decisions x where x.column_name not like '%>%' order by x.table_name, x.column_name loop
    execute format('drop trigger if exists %I on public.%I', 'member_not_joined_' || d.column_name, d.table_name);
    if d.new_row_when is not null then
      execute format('create trigger %I before insert or update of %I on public.%I for each row execute function public.member_not_joined(%L)',
                     'member_not_joined_' || d.column_name, d.column_name, d.table_name, d.column_name);
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.member_column_guards_set() from public, anon, authenticated;
select public.member_column_guards_set();

-- Replaces [p_old], which stands in the function exactly once, by [p_new].
create or replace function pg_temp.patch(p_function regprocedure, p_old text, p_new text)
returns void language plpgsql as $fn$
declare
  v_def text := pg_get_functiondef(p_function);
begin
  if (length(v_def) - length(replace(v_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once in %', p_function using errcode = 'XX000';
  end if;
  execute replace(v_def, p_old, p_new);
end;
$fn$;

-- What is asked before a record is offered, invoiced or booked for says no to a joined one.
-- a record that was joined stays joined when its house takes the person back
select pg_temp.patch('public.house_member_return_columns()', '"kept": ["id"', '"kept": ["id", "joined_into"');
select pg_temp.patch('public.billing_customer_ok(uuid,uuid)', 'and not m.is_kiosk', 'and not m.is_kiosk and m.joined_into is null');
select pg_temp.patch('public.session_bookable(uuid,uuid)', 'and m.id = p_member_id', 'and m.id = p_member_id and m.joined_into is null');
-- the other house of a pair is linked with the record that stays, though both hold the same VAT number
select pg_temp.patch('public.business_link_match(text,uuid,uuid)', 'and b.archived_at is null',
  'and b.archived_at is null and not exists (select 1 from public.members m where m.id = b.member_id and m.joined_into is not null)');
-- a supplier who is the person of a joined record is named with the one that stays, once
select pg_temp.patch('public.supplier_party_members_v1(uuid)', '''member'', m.id)', '''member'', public.member_record_kept(m.id))');
select pg_temp.patch('public.supplier_party_members_v1(uuid)', 'and (m.status in (',
  'and (m.joined_into is null or not exists (select 1 from public.members k where k.id = public.member_record_kept(m.id)
                                                       and public.directory_person_canonical(k.person_id) = public.directory_person_canonical(s.person_id)))
        and (m.status in (');
-- an access to invoices is offered for the record that stays
select pg_temp.patch('public.billing_access_invite_v1(uuid,uuid,uuid)', 'and m.workspace_id = p_workspace and (m.status', 'and m.workspace_id = p_workspace and m.joined_into is null and (m.status');
-- Whether a record of a person is one that is answered at all: no terminal, nobody whose data were erased, and none that was joined.
-- restates 1435 (member_is_somebody): 2 of 5 lines change
create or replace function public.member_is_somebody(p_member public.members)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not p_member.is_kiosk and p_member.joined_into is null
         and not (p_member.status in ('exited', 'pending') and public.member_erased(p_member.id))
$fn$;
revoke execute on function public.member_is_somebody(public.members) from public, anon, authenticated;
select pg_temp.patch('public.billing_customers_v1(uuid,boolean)', 'where b.workspace_id = p_workspace', 'where b.workspace_id = p_workspace and m.joined_into is null');

-- ── 3. the preview ───────────────────────────────────────────────────────────────────────────────────────────────────

-- The details of a record as they are compared: what it is invoiced as, else what was entered for it, else the person's own.
-- For a reader ([p_shown]) a value is null where the caller does not read its source: each source by the rule it is read by elsewhere.
create or replace function public.record_join_details(p_member uuid, p_shown boolean)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(k, case
           when b.j ->> k is not null then case when not p_shown or public.billing_customers_readable(m.workspace_id) then btrim(b.j ->> k) end
           -- not read: also a field it does not hold is no answer, or an empty one would tell what it holds
           when p_shown and m.managed_identity <> '{}'::jsonb and not public.can_manage_managed_profile(m.id) then null
           when nullif(m.managed_identity, '{}'::jsonb) ->> k is not null then btrim(m.managed_identity ->> k)
           when p.j ->> k is not null
             then case when not p_shown or 'operational' = any (public.member_profile_purposes(m.workspace_id, m.user_id)) then btrim(p.j ->> k) end
           else '' end), '{}'::jsonb)
         || jsonb_build_object('payment_method', case when not p_shown or public.billing_customers_readable(m.workspace_id)
                                                      then coalesce(m.default_payment_method, '') end)
    from public.members m
    left join lateral (select to_jsonb(x) as j from public.billing_parties x where x.member_id = m.id) b on true
    left join lateral (select to_jsonb(x) as j from public.profiles x where x.id = m.user_id) p on true
    cross join unnest(array['first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'country_code', 'vat_id', 'legal_id', 'email', 'phone']) k
   where m.id = p_member group by m.id
$fn$;
revoke execute on function public.record_join_details(uuid, boolean) from public, anon, authenticated;

-- Lets through whoever manages the members and the customers, where that is on.
create or replace function public.records_join_guard(p_workspace uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace, 'manageMembers', null, 'joining records needs the right to manage members and customers');
  perform public.command_actor(p_workspace, 'manageBillingCustomers', null, 'joining records needs the right to manage members and customers');
  perform public.require_feature(p_workspace, 'billingCustomers');
end;
$fn$;
revoke execute on function public.records_join_guard(uuid) from public, anon, authenticated;

-- What a new booking meets, each rule in a function of its own, so that a booking that changes hands meets the same.
-- Refuses [p_booking] where its member has as many bookings at that time as they may.
create or replace function public.assert_one_place(p_booking public.reservations)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_allowance int;
  v_overlaps int;
begin
  if p_booking.status in ('reserved', 'checked_in') and not p_booking.rented
       and not public.seat_is_resource(p_booking.seat_id) then
    v_allowance := public.member_simultaneous_allowance(p_booking.member_id);
    select count(*) into v_overlaps from public.reservations r
      where r.member_id = p_booking.member_id
        and r.id <> p_booking.id and not r.rented
        and not public.seat_is_resource(r.seat_id)
        and r.status in ('reserved', 'checked_in')
        and tstzrange(r.starts_at, r.ends_at)
            && tstzrange(p_booking.starts_at, p_booking.ends_at);
    if v_overlaps >= v_allowance then
      -- the client pins the leading substring; the count is context
      raise exception 'you already have a reservation in that period (at most % at a time)',
        v_allowance using errcode = 'DKK19';
    end if;
  end if;
end;
$fn$;
revoke execute on function public.assert_one_place(public.reservations) from public, anon, authenticated;
-- restates 1110 (enforce_one_place): the rule itself moved to assert_one_place, word for word
create or replace function public.enforce_one_place()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.assert_one_place(new);
  return new;
end;
$fn$;
revoke execute on function public.enforce_one_place() from public, anon, authenticated;

-- Refuses where [p_member] has more open bookings than they may.
create or replace function public.assert_reservation_limit(p_member uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_limit int;
  v_active int;
begin
  select max_active_reservations into v_limit
    from public.members where id = p_member;
  if v_limit is null then return; end if;
  select count(*) into v_active from public.reservations r
    where r.member_id = p_member and not r.rented
      and r.status in ('reserved', 'checked_in')
      and r.ends_at > now();
  if v_active > v_limit then
    -- the client pins the substring 'reservation limit'
    raise exception 'reservation limit reached — at most % open reservations',
      v_limit using errcode = 'DKK03';
  end if;
end;
$fn$;
revoke execute on function public.assert_reservation_limit(uuid) from public, anon, authenticated;
-- restates 1408 (enforce_reservation_limit): the rule itself moved to assert_reservation_limit, word for word
create or replace function public.enforce_reservation_limit()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if not new.rented then perform public.assert_reservation_limit(new.member_id); end if;
  return new;
end;
$fn$;
revoke execute on function public.enforce_reservation_limit() from public, anon, authenticated;

-- Whether [p_member] could hold the bookings [p_ids] beside their own. The bookings are given to them, the rules of a new booking
-- are asked (a billing customer holds none), and all of it is taken back: the rules read what is booked, so nothing here counts for itself.
create or replace function public.record_places_fit(p_member uuid, p_ids uuid[])
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  r public.reservations;
  v_fits boolean := false;
begin
  begin
    update public.reservations set member_id = p_member where id = any (p_ids);
    for r in select * from public.reservations where id = any (p_ids) loop
      perform public.assert_one_place(r);
      perform public.assert_member_quota(p_member, r.starts_at);
    end loop;
    perform public.assert_reservation_limit(p_member);
    v_fits := true;
    raise exception 'the trial is over' using errcode = 'DKU22';
  exception when sqlstate 'DKU22' or sqlstate 'DKU01' or sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK19' then
    return v_fits;
  end;
end;
$fn$;
revoke execute on function public.record_places_fit(uuid, uuid[]) from public, anon, authenticated;

-- What joining [p_goes] into [p_stays] would do: the rows that move and those that stay by kind, every reason against it, and a
-- revision that changes with either record or with anything that would move.
create or replace function public.records_join_plan(p_workspace uuid, p_stays uuid, p_goes uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  s public.members;
  g public.members;
  v_s jsonb := public.record_join_details(p_stays, false);
  v_g jsonb := public.record_join_details(p_goes, false);
  v_ss jsonb := public.record_join_details(p_stays, true);
  v_gs jsonb := public.record_join_details(p_goes, true);
  v_rule public.member_column_decisions;
  v_no text[] := '{}';
  v_rows jsonb;
  v_moves jsonb := '{}'::jsonb;
  v_moved jsonb := '[]'::jsonb;
  v_hit boolean;
  v_member uuid;
  v_key text;
begin
  select * into s from public.members where id = p_stays and workspace_id = p_workspace;
  select * into g from public.members where id = p_goes and workspace_id = p_workspace;
  if s.id is null or g.id is null then
    raise exception 'unknown record' using errcode = 'DKQ06', detail = 'record_id';
  end if;
  if s.id = g.id then return jsonb_build_object('stays', s.id, 'goes', g.id, 'refused', jsonb_build_array('same_record')); end if;
  if s.joined_into is not null or g.joined_into is not null then v_no := v_no || 'joined'::text; end if;
  if not public.member_is_somebody(s) and s.joined_into is null or not public.member_is_somebody(g) and g.joined_into is null then
    v_no := v_no || 'nobody'::text;
  end if;
  if s.user_id is not null and g.user_id is not null then v_no := v_no || 'both_login'::text;
  elsif g.user_id is not null then v_no := v_no || 'login_goes'::text; end if;
  -- a membership that runs has a plan, limits and bills of its own: it ends first, or is the one that stays
  if g.status not in ('customer', 'exited') then v_no := v_no || 'member_goes'::text; end if;
  -- somebody else decides about a person's own records: afterwards that person reads both
  if auth.uid() in (s.user_id, g.user_id) then v_no := v_no || 'own_record'::text; end if;
  -- A detail that decides is compared only where the caller reads it on both sides. Where not, one reason says so, whatever
  -- the values are, and somebody who reads them has to join the two.
  foreach v_key in array array['vat_id', 'legal_id'] loop
    if v_ss ->> v_key is null or v_gs ->> v_key is null then v_no := v_no || 'details_not_seen'::text;
    elsif upper(regexp_replace(v_ss ->> v_key, '[^A-Za-z0-9]', '', 'g')) <> upper(regexp_replace(v_gs ->> v_key, '[^A-Za-z0-9]', '', 'g'))
          and v_ss ->> v_key <> '' and v_gs ->> v_key <> '' then v_no := v_no || v_key; end if;
  end loop;
  if v_ss ->> 'company' is null or v_gs ->> 'company' is null then v_no := v_no || 'details_not_seen'::text;
  elsif (v_ss ->> 'company' = '') <> (v_gs ->> 'company' = '') then v_no := v_no || 'person_and_company'::text; end if;
  if (select count(distinct l.member_id) from public.billing_party_links l
       where l.member_id in (s.id, g.id) and l.state in ('requested', 'confirmed')) = 2 then v_no := v_no || 'both_linked'::text; end if;
  foreach v_member in array array[s.id, g.id] loop
    if exists (select 1 from public.client_records r where r.member_id = v_member)
       and public.client_record_access(p_workspace, v_member) is null then v_no := v_no || 'client_record'::text; end if;
  end loop;
  for v_rule in select * from public.member_column_decisions d where d.stops_when is not null or d.moves_when is not null
                 order by d.table_name collate "C", d.column_name collate "C" loop
    if v_rule.stops_when is not null then
      execute format('select exists (select 1 from public.%I t where t.%I = any ($3) and (%s) and $1 is not null and $2 is not null)',
                     v_rule.table_name, v_rule.column_name, v_rule.stops_when)
        into v_hit using g.id, s.id, case when v_rule.stops_side = 'either' then array[g.id, s.id] else array[g.id] end;
      if v_hit then v_no := v_no || v_rule.stops_for; end if;
    end if;
    if v_rule.moves_when is not null then
      execute format('select coalesce(jsonb_agg(jsonb_build_object(''table'', %L, ''id'', t.id, ''row'', public.record_join_row(to_jsonb(t))) order by t.id), ''[]''::jsonb)
                        from public.%I t where t.%I = $1 and $2 is not null and (%s)',
                     v_rule.table_name, v_rule.table_name, v_rule.column_name, v_rule.moves_when)
        into v_rows using g.id, s.id;
      if v_rows <> '[]'::jsonb then
        v_moves := v_moves || jsonb_build_object(v_rule.kind, jsonb_array_length(v_rows));
        v_moved := v_moved || v_rows;
      end if;
    end if;
  end loop;
  if v_moves ? 'places' and not public.record_places_fit(s.id, (select array_agg((x ->> 'id')::uuid) from jsonb_array_elements(v_moved) x
                                                                  where x ->> 'table' = 'reservations')) then
    v_no := v_no || 'place_booked'::text;
  end if;
  select coalesce(array_agg(distinct x order by x), '{}') into v_no from unnest(v_no) x;
  return jsonb_build_object(
    'stays', s.id, 'goes', g.id, 'refused', to_jsonb(v_no), 'moves', v_moves, 'moved', v_moved,
    'stay', jsonb_build_object(
      -- numbers and amounts of invoices are for who sees the finances of this record; null says they are not shown
      'invoices', case when public.may_view_member_finances(g.id)
                       then (select count(*) from public.invoices i where i.member_id = any (public.member_records(g.id))) end,
      'past_classes', (select count(*) from public.session_bookings b join public.sessions x on x.id = b.session_id
                        where b.member_id = any (public.member_records(g.id)) and x.starts_at <= now())),
    'open', case when public.may_view_member_finances(g.id) then (select coalesce(jsonb_object_agg(o.currency, o.cents), '{}'::jsonb)
               from (select i.currency, sum(i.amount_cents) as cents
                       from public.customer_statement_items(p_workspace, g.id, 'infinity'::timestamptz) i group by i.currency) o) end,
    'revision', md5(public.record_join_row(to_jsonb(s))::text || public.record_join_row(to_jsonb(g))::text || v_s::text || v_g::text || v_moved::text));
end;
$fn$;
revoke execute on function public.records_join_plan(uuid, uuid, uuid) from public, anon, authenticated;

-- A row without what the system writes into every row, so that two readings of an untouched row are equal.
create or replace function public.record_join_row(p_row jsonb)
returns jsonb language sql immutable set search_path = public as $fn$
  select p_row - array['created_datetime', 'modified_datetime', 'company_id', 'site_id', 'created_by_user', 'modified_by_user']
$fn$;
revoke execute on function public.record_join_row(jsonb) from public, anon, authenticated;

-- Both records field by field where they differ, and for each of the two ways round what moves, what stays, the revision to
-- send with the joining and every reason against it. Leaves nothing written: only the trial of the bookings writes, and takes it back.
create or replace function public.records_join_preview_v1(p_workspace uuid, p_one uuid, p_other uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_one jsonb;
  v_other jsonb;
  v_shown_one jsonb := public.record_join_details(p_one, true);
  v_shown_other jsonb := public.record_join_details(p_other, true);
begin
  perform public.records_join_guard(p_workspace);
  v_one := public.records_join_plan(p_workspace, p_one, p_other) - 'moved';
  v_other := public.records_join_plan(p_workspace, p_other, p_one) - 'moved';
  return jsonb_build_object(
    'one', p_one, 'other', p_other,
    'numbers', (select jsonb_object_agg(m.id, m.member_number) from public.members m where m.id in (p_one, p_other)),
    'differs', (select coalesce(jsonb_object_agg(a.key, jsonb_build_object('one', a.value, 'other', b.value)), '{}'::jsonb)
                  from jsonb_each_text(v_shown_one) a join jsonb_each_text(v_shown_other) b on b.key = a.key and b.value <> a.value),
    -- the fields the caller does not read in one of the two. Whether those differ is not said: next to a value that is
    -- read, "they are the same" would be the value
    'not_shown', (select coalesce(jsonb_agg(a.key order by a.key), '[]'::jsonb)
                    from jsonb_each_text(v_shown_one) a join jsonb_each_text(v_shown_other) b on b.key = a.key
                   where a.value is null or b.value is null),
    'one_stays', v_one, 'other_stays', v_other);
end;
$fn$;
revoke execute on function public.records_join_preview_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.records_join_preview_v1(uuid, uuid, uuid) to authenticated;

-- ── 4. the joining ───────────────────────────────────────────────────────────────────────────────────────────────────

-- Takes the rows that would move with [p_goes] without waiting for them. Whoever holds one of them may itself be waiting for the
-- record, to write an invoice for a draft for instance: then the joining gives way and is asked again.
create or replace function public.record_rows_hold(p_stays uuid, p_goes uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  d public.member_column_decisions;
begin
  for d in select * from public.member_column_decisions x where x.moves_when is not null order by x.table_name collate "C" loop
    execute format('select 1 from public.%I t where t.%I = $1 and $2 is not null and (%s) order by t.id for update nowait', d.table_name, d.column_name, d.moves_when)
      using p_goes, p_stays;
  end loop;
exception when lock_not_available then
  perform public.refuse('DKU23', null, 'one of the records is being changed by somebody else');
end;
$fn$;
revoke execute on function public.record_rows_hold(uuid, uuid) from public, anon, authenticated;

-- Joins [p_goes] into [p_stays]: what lies ahead moves, all else keeps the record it was written with.
create or replace function public.records_join_v1(p_workspace uuid, p_stays uuid, p_goes uuid, p_revision text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text := md5(concat_ws('|', p_workspace, p_stays, p_goes, p_revision));
  v_done jsonb;
  v_plan jsonb;
  v_row jsonb;
  v_rule public.member_column_decisions;
  v_id uuid;
  v_moved jsonb := '[]'::jsonb;
  v_new jsonb;
begin
  perform public.records_join_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'records_join', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  -- the smaller id first, whichever stays: two joinings of the same pair wait for each other instead of blocking
  perform 1 from public.members m where m.workspace_id = p_workspace and m.id in (p_stays, p_goes) order by m.id for update;
  perform public.record_rows_hold(p_stays, p_goes);
  v_plan := public.records_join_plan(p_workspace, p_stays, p_goes);
  if v_plan -> 'refused' <> '[]'::jsonb then
    perform public.refuse('DKU22', jsonb_build_object('reasons', v_plan -> 'refused'), 'these two records cannot be joined');
  end if;
  if v_plan ->> 'revision' is distinct from p_revision then
    perform public.refuse('DKU23', null, 'one of the records changed since it was read');
  end if;
  for v_row in select value from jsonb_array_elements(v_plan -> 'moved') loop
    select * into v_rule from public.member_column_decisions d where d.table_name = v_row ->> 'table' and d.moves_when is not null;
    -- the record that stays keeps its own preferred contact, code and address
    execute format('update public.%1$I t set %2$I = $2 %3$s where t.id = $1 returning public.record_join_row(to_jsonb(t))',
                   v_rule.table_name, v_rule.column_name,
                   case v_rule.table_name
                     when 'customer_contacts' then ', preferred = t.preferred and not exists (select 1 from public.customer_contacts o where o.member_id = $2 and o.preferred)'
                     when 'customer_addresses' then ', default_for_delivery = t.default_for_delivery and not exists (select 1 from public.customer_addresses o where o.member_id = $2 and o.default_for_delivery)'
                     when 'customer_item_codes' then ', preferred = t.preferred and not exists (select 1 from public.customer_item_codes o where o.customer_id = $2 and o.item_id = t.item_id and o.variant_id is not distinct from t.variant_id and o.unit is not distinct from t.unit and o.preferred and o.active)'
                     else '' end)
      into v_new using (v_row ->> 'id')::uuid, p_stays;
    v_moved := v_moved || jsonb_build_array(jsonb_build_object('table', v_row -> 'table', 'id', v_row -> 'id',
      'preferred', coalesce(v_row -> 'row' -> 'preferred', v_row -> 'row' -> 'default_for_delivery'), 'after', md5(v_new::text)));
  end loop;
  -- an access somebody was given to the invoices of the record that goes ends with it
  perform public.billing_access_end_all(p_goes, 'the record was joined with another');
  perform set_config('deskilo.records_joining', 'on', true);
  update public.members set joined_into = p_stays where id = p_goes;
  perform set_config('deskilo.records_joining', '', true);
  insert into public.record_joinings (workspace_id, stays_id, goes_id, joined_by, moved)
  values (p_workspace, p_stays, p_goes, public.session_caller_member(p_workspace), v_moved) returning id into v_id;
  return public.request_finish(p_workspace, p_request_id, 'records_join', v_digest,
           jsonb_build_object('id', v_id, 'stays', p_stays, 'goes', p_goes, 'moves', v_plan -> 'moves', 'stay', v_plan -> 'stay'));
end;
$fn$;
revoke execute on function public.records_join_v1(uuid, uuid, uuid, text, uuid) from public, anon;
grant execute on function public.records_join_v1(uuid, uuid, uuid, text, uuid) to authenticated;

-- ── 5. one person, several records ───────────────────────────────────────────────────────────────────────────────────

-- The statement and the open amounts of a record hold those of every record joined into it, each document once.
select pg_temp.patch('public.customer_statement_items(uuid,uuid,timestamptz)', 'array[p_member_id]', 'public.member_records(p_member_id)');

-- The record that stands for [p_member]: the one it was joined into, to the end of the chain, or itself. Asked for every invoice
-- of a business, so a record of its own is answered with one look.
create or replace function public.member_record_kept(p_member uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select case when m.joined_into is null then m.id else (
           with recursive r as (
             select m.id as id, m.joined_into as next
             union select n.id, n.joined_into from r join public.members n on n.id = r.next)
           select r.id from r where r.next is null) end
    from public.members m where m.id = p_member
$fn$;
revoke execute on function public.member_record_kept(uuid) from public, anon, authenticated;

-- Whether two records stand for the same person or company.
create or replace function public.member_same_person(p_one uuid, p_other uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_one = p_other or public.member_record_kept(p_one) = public.member_record_kept(p_other)
$fn$;
revoke execute on function public.member_same_person(uuid, uuid) from public, anon, authenticated;

-- Whether a payment of [p_payer] may name an invoice of [p_owner]: their own, or one of a record joined with theirs that the caller
-- reads. An access somebody was given to one record's invoices pays for that record alone.
create or replace function public.member_pays_for(p_payer uuid, p_owner uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_payer = p_owner or (public.member_same_person(p_payer, p_owner) and public.may_view_member_finances(p_owner))
$fn$;
revoke execute on function public.member_pays_for(uuid, uuid) from public, anon, authenticated;

-- Has [p_function] read every record of the person where it read one: [p_old] stands there [p_times] times.
create or replace function pg_temp.patch_all(p_function regprocedure, p_old text, p_new text, p_times int)
returns void language plpgsql as $fn$
declare
  v_def text := pg_get_functiondef(p_function);
begin
  if (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old) <> p_times then
    raise exception 'anchor found % times in %', (length(v_def) - length(replace(v_def, p_old, ''))) / length(p_old), p_function using errcode = 'XX000';
  end if;
  execute replace(v_def, p_old, p_new);
end;
$fn$;
-- A file taken over again that names a joined record means the one that stays.
select pg_temp.patch('public.take_on_known(public.take_on_batches,uuid[])', 'select distinct on (o.key) o.key, o.record_id,',
  $a$select distinct on (o.key) o.key, case when p_batch.kind = 'customers' then coalesce(public.member_record_kept(o.record_id), o.record_id) else o.record_id end as record_id,$a$);
select pg_temp.patch('public.take_on_known(public.take_on_batches,uuid[])', 'where m.id = o.record_id', 'where m.id = public.member_record_kept(o.record_id)');
select pg_temp.patch('public.take_on_known(public.take_on_batches,uuid[])', 'select f.key, f.record_id, false',
  $a$select f.key, case when p_batch.kind = 'customers' then coalesce(public.member_record_kept(f.record_id), f.record_id) else f.record_id end, false$a$);

-- Readers of money answer for the person: each amount is read from its own document once, whichever record it was written with.
-- What is worked out for one month of one membership stays with one row (member_statement, invoice_lines_for, create_invoice,
-- preview_invoices_v1): the invoice of that month is written from it.

-- the person behind the record that stays reads what was joined into it
select pg_temp.patch('public.may_view_member_finances(uuid)', '(m.user_id = auth.uid()',
  '(m.user_id = auth.uid()
            or (m.joined_into is not null and exists (select 1 from public.members k
                                                       where k.id = public.member_record_kept(m.id) and k.user_id = auth.uid()))');
select pg_temp.patch('public.my_finance_subjects()', 'select m.id from public.members m where', 'select unnest(public.member_records(m.id)) from public.members m where');
select pg_temp.patch_all('public.customer_statement_period_v1(uuid,uuid,date,date)', 'i.member_id = p_member_id', 'i.member_id = any (public.member_records(p_member_id))', 3);
select pg_temp.patch('public.customer_statement_period_v1(uuid,uuid,date,date)', 'le.member_id = p_member_id', 'le.member_id = any (public.member_records(p_member_id))');
select pg_temp.patch('public.customer_statement_period_v1(uuid,uuid,date,date)', 'cm.from_member_id = p_member_id', 'cm.from_member_id = any (public.member_records(p_member_id))');
select pg_temp.patch_all('public.customer_statement_moves(uuid,uuid,jsonb,jsonb,timestamptz,text)', 'public.invoice_member_matches_at(p_workspace_id, p_member_id,', 'public.invoice_members_matches_at(p_workspace_id, public.member_records(p_member_id),', 2);
select pg_temp.patch('public.customer_statement_moves(uuid,uuid,jsonb,jsonb,timestamptz,text)', 'public.invoice_member_match_payments_at(p_workspace_id, p_member_id,', 'public.invoice_members_match_payments_at(p_workspace_id, public.member_records(p_member_id),');
-- the invoice of a month took the credits of its own record only
select pg_temp.patch('public.customer_statement_moves(uuid,uuid,jsonb,jsonb,timestamptz,text)', 'x.member_id = p_member_id', 'x.member_id = le.member_id');
select pg_temp.patch('public.member_account(uuid)', $a$'legacy' and i.member_id = p_member_id$a$, $a$'legacy' and i.member_id = le.member_id$a$);
select pg_temp.patch('public.member_account(uuid)', 'where le.member_id = p_member_id', 'where le.member_id = any (public.member_records(p_member_id))');
select pg_temp.patch_all('public.member_account(uuid)', 'where i.member_id = p_member_id', 'where i.member_id = any (public.member_records(p_member_id))', 2);
select pg_temp.patch('public.usage_records_for(uuid,text,uuid)', 'u.member_id = p_member_id', 'u.member_id = any (public.member_records(p_member_id))');
select pg_temp.patch('public.usage_records_read_v1(uuid,text,uuid)', 'u.member_id = p_member_id', 'u.member_id = any (public.member_records(p_member_id))');
select pg_temp.patch('public.usage_records_read_v1(uuid,text,uuid)', 'r.member_id = p_member_id', 'r.member_id = any (public.member_records(p_member_id))');
select pg_temp.patch('public.same_person_v1(uuid,jsonb,text,uuid)', 'i.member_id = p.id', 'i.member_id = any (public.member_records(p.id))');
-- lists and rankings over all customers: the record that went has no line of its own
select pg_temp.patch('public.business_receivable_rows(uuid)', 'i.member_id, i.member_name, i.currency', 'public.member_record_kept(i.member_id) as member_id, i.member_name, i.currency');
select pg_temp.patch_all('public.kpi_customer_quality(uuid,text,text)', 'select i.member_id, sum(', 'select public.member_record_kept(i.member_id) as member_id, sum(', 2);
select pg_temp.patch('public.kpi_customer_quality(uuid,text,text)', 'select distinct on (i.member_id) i.member_id, i.member_name as name', 'select distinct on (public.member_record_kept(i.member_id)) public.member_record_kept(i.member_id) as member_id, i.member_name as name');
select pg_temp.patch('public.kpi_customer_quality(uuid,text,text)', 'order by i.member_id, i.issued_at desc', 'order by 1, i.issued_at desc');
-- a person's own overview: an invoice of the joined record is paid by the one that stays
-- the invoices of a person are the same for the assistant they ask; whom it finds among the clients is who may be booked
select pg_temp.patch('public.mcp_read_v1(uuid,members,text,jsonb)', 'i.member_id = p_member.id', 'i.member_id = any (public.member_records(p_member.id))');
select pg_temp.patch('public.my_finance_overview_v2()', 'i.member_id as financial_subject_id', 'mem.id as financial_subject_id');
select pg_temp.patch('public.my_finance_overview_v2()', 'join public.members mem on mem.id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
      left join lateral', 'join public.members mem on mem.id = public.member_record_kept(i.member_id)
      join public.workspaces w on w.id = i.workspace_id
      left join lateral');
select pg_temp.patch_all('public.my_finance_overview_v2()', 'pi.member_id = i.member_id', 'pi.member_id = any (public.member_records(mem.id))', 2);
select pg_temp.patch('public.my_finance_overview_v2()', 'e.subject_member_id = i.member_id', 'e.subject_member_id = any (public.member_records(mem.id))');
select pg_temp.patch('public.invoice_payment_received(uuid)', 'pi.member_id = i.member_id', 'pi.member_id = any (public.member_records(public.member_record_kept(i.member_id)))');

-- what is still owed for a class or a course that was attended, whole or after a deposit, is charged to the record that stays, or
-- taken from its passes
select pg_temp.patch('public.session_place_invoice(uuid,uuid,uuid)', 'p_request_id, b.member_id,', 'p_request_id, public.member_record_kept(b.member_id),');
select pg_temp.patch('public.session_enrolment_invoice(uuid,uuid,uuid)', 'p_request_id, e.member_id,', 'p_request_id, public.member_record_kept(e.member_id),');
select pg_temp.patch('public.session_entitlement_take(uuid,uuid)', 'p_workspace_id, v_booking.member_id, v_booking.session_id', 'p_workspace_id, public.member_record_kept(v_booking.member_id), v_booking.session_id');
select pg_temp.patch('public.session_deposit_remainder(uuid)', 'select v_s.workspace_id, b.member_id,', 'select v_s.workspace_id, public.member_record_kept(b.member_id),');
-- A payment or credit of one record settles an invoice of the other.
select pg_temp.patch('public.payment_invoice_capacity_v1(uuid,uuid)', 'i.member_id = v_payment.member_id', 'i.member_id = any (public.member_records(public.member_record_kept(v_payment.member_id)))');
select pg_temp.patch('public.match_invoice_part(members,uuid,uuid,text,text,integer,uuid)', 'and member_id = v_invoice.member_id', 'and public.member_same_person(member_id, v_invoice.member_id)');
select pg_temp.patch('public.match_invoice_part(members,uuid,uuid,text,text,integer,uuid)', $a$'legacy' and i.member_id = v_invoice.member_id$a$, $a$'legacy' and i.member_id = v_payment.member_id$a$);
select pg_temp.patch('public.check_standalone_payment_claim(uuid,uuid,uuid[],text)', 'i.member_id = p_subject', 'public.member_pays_for(p_subject, i.member_id)');
select pg_temp.patch('public.open_payment_intent(uuid,uuid,text,text,integer,text,uuid,uuid[])', 'i.member_id = p_member_id', 'public.member_pays_for(p_member_id, i.member_id)');
select pg_temp.patch('public.open_standalone_payment_intent_v1(uuid,uuid,text,integer,text,uuid,uuid[])', 'i.member_id = p_financial_subject_id', 'public.member_pays_for(p_financial_subject_id, i.member_id)');
-- who may name the invoices was asked when the payment was opened
select pg_temp.patch_all('public.hand_payment_intent(uuid)', 'i.member_id = v_intent.member_id', 'public.member_same_person(i.member_id, v_intent.member_id)', 2);
-- a movement of the bank: one customer where the invoices are of one person, and what is written new names the record that stays
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'v_whole and v_invoice.member_id <> v_member', 'v_whole and not public.member_same_person(v_invoice.member_id, v_member)');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'count(distinct i.member_id)', 'count(distinct public.member_record_kept(i.member_id))');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'select member_id into v_member from public.invoices', 'select public.member_record_kept(member_id) into v_member from public.invoices');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'select i.member_id, sum(', 'select public.member_record_kept(i.member_id) as member_id, sum(');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'group by i.member_id order by min(n)', 'group by 1 order by min(n)');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'le.member_id = v_who.member_id', 'le.member_id = any (public.member_records(v_who.member_id))');
select pg_temp.patch('public.allocate_bank_line_v1(uuid,jsonb,text,uuid)', 'i.member_id = v_who.member_id', 'i.member_id = any (public.member_records(v_who.member_id))');
-- Whether a payment may name these invoices of the person who pays.
-- restates 0797, 0820 and 0901 (check_payment_claim): 1 of 60 lines change
create or replace function public.check_payment_claim(p_workspace uuid, p_member uuid, p_ids uuid[], p_period text, p_currency text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_months text;
  v_bad text;
begin
  if coalesce(cardinality(p_ids), 0) = 0 then
    raise exception 'a payment of invoices names at least one invoice' using errcode = 'DKC01';
  end if;
  -- One answer for another member's invoice, an unknown id and another
  -- business's invoice, before anything about them is read back.
  if exists (select 1 from unnest(p_ids) x
              where not exists (select 1 from public.invoices i
                                 where i.id = x and i.workspace_id = p_workspace
                                   and public.member_pays_for(p_member, i.member_id))) then
    raise exception 'an invoice of this payment is not one of yours to pay' using errcode = 'DKC02';
  end if;
  if exists (select 1 from public.invoices i
              where i.id = any (p_ids) and i.source = 'standalone') then
    raise exception 'monthly and standalone invoices are paid separately: pay the standalone ones on their own'
      using errcode = 'DKC14';
  end if;
  select string_agg(distinct i.period, ', ' order by i.period) into v_months
    from public.invoices i where i.id = any (p_ids);
  if (select count(distinct i.period) from public.invoices i where i.id = any (p_ids)) > 1 then
    raise exception 'a payment settles invoices of one month: this selection spans %', v_months using errcode = 'DKC03';
  end if;
  if p_period is not null and p_period <> v_months then
    raise exception 'these invoices are of %, not of %', v_months, p_period using errcode = 'DKC04';
  end if;
  -- Every invoice in the payment's currency (so all in one), as
  -- apply_payment_to_invoices refuses another (0718).
  select string_agg(i.number || ' (' || i.currency || ')', ', ' order by i.number) into v_bad
    from public.invoices i
   where i.id = any (p_ids) and upper(i.currency) <> upper(p_currency);
  if v_bad is not null then
    raise exception 'a payment in % settles invoices in %: not %', p_currency, p_currency, v_bad
      using errcode = 'DKC11';
  end if;
  -- The rule match_invoice_part refuses by: what a claim names, its
  -- settlement can take.
  select string_agg(i.number, ', ' order by i.number) into v_bad
    from public.invoices i
   where i.id = any (p_ids) and public.invoice_match_blocker(i.id) is not null;
  if v_bad is not null then
    raise exception '% cannot take a payment now', v_bad using errcode = 'DKC05';
  end if;
  select string_agg(format('%s is already in %s', i.number, o.reason), '; ' order by i.number) into v_bad
    from public.open_claim_invoices(p_workspace) o
    join public.invoices i on i.id = o.invoice_id
   where o.invoice_id = any (p_ids);
  if v_bad is not null then
    raise exception '%', v_bad using errcode = 'DKC06';
  end if;
end;
$fn$;
revoke execute on function public.check_payment_claim(uuid,uuid,uuid[],text,text) from public, anon, authenticated;

-- Restating these three whole would mean to change their older refusals, which apps of the last release read.
select pg_temp.patch('public.record_payment(uuid,uuid,integer,text,text,date,text,uuid[],uuid)', 'i.member_id = p_member_id', 'public.member_pays_for(p_member_id, i.member_id)');
select pg_temp.patch('public.record_standalone_payment_v1(uuid,uuid,integer,text,text,date,uuid[],uuid)', 'i.member_id = p_financial_subject_id', 'public.member_pays_for(p_financial_subject_id, i.member_id)');
select pg_temp.patch('public.match_bank_line_v1(uuid,uuid,text,text)', '(v_line.workspace_id, v_invoice.member_id,', '(v_line.workspace_id, public.member_record_kept(v_invoice.member_id),');
select pg_temp.patch('public.match_bank_line_v1(uuid,uuid,text,text)', 'if v_ledger_member is distinct from v_invoice.member_id then', 'if not coalesce(public.member_same_person(v_ledger_member, v_invoice.member_id), false) then');


-- The part of an erasure that is done record by record: the details, the billing record, the accesses and the addresses of every
-- record of the person. Issued documents hold their own copy and stay as the law keeps them.
create or replace function public.member_records_erase(p_workspace uuid, p_member uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
begin
  foreach v_id in array public.member_records(p_member) loop
    delete from public.member_notes where from_member_id = v_id;
    perform public.customer_addresses_erase(p_workspace, v_id);
    perform public.take_on_values_erase(p_workspace, v_id);
    perform public.member_absences_erase(p_workspace, v_id);
    perform public.client_records_erase(p_workspace, v_id);
    perform public.employee_bank_erase(p_workspace, v_id);
    if v_id <> p_member then
      update public.billing_parties set first_name = '', last_name = '-', company = '', street = '', postal_code = '', city = '', email = '',
             phone = '', vat_id = '', legal_id = '', archived_at = coalesce(archived_at, now()), revision = revision + 1
       where member_id = v_id;
      -- a billing customer holds no managed profile, and is not to be written there
      update public.members set managed_identity = '{}'::jsonb, managed_name = null
       where id = v_id and status <> 'customer' and (managed_identity <> '{}'::jsonb or managed_name is not null);
      perform public.billing_access_end_all(v_id, 'the membership was erased');
    end if;
  end loop;
end;
$fn$;
revoke execute on function public.member_records_erase(uuid, uuid) from public, anon, authenticated;

select pg_temp.patch('public.erase_my_membership(uuid)', $a$  delete from public.member_notes where from_member_id = v_me.id;
  perform public.customer_addresses_erase(p_workspace_id, v_me.id);
  perform public.take_on_values_erase(p_workspace_id, v_me.id);
  perform public.member_absences_erase(p_workspace_id, v_me.id);
  perform public.client_records_erase(p_workspace_id, v_me.id);
  perform public.employee_bank_erase(p_workspace_id, v_me.id);
$a$, $a$  perform public.member_records_erase(p_workspace_id, v_me.id);
$a$);
select pg_temp.patch_all('public.erase_my_membership(uuid)', 'v.member_id = v_me.id', 'v.member_id = any (public.member_records(v_me.id))', 3);
select pg_temp.patch_all('public.export_my_data(uuid)', 'member_id = v_me.id', 'member_id = any (public.member_records(v_me.id))', 10);
select pg_temp.patch('public.export_my_data(uuid)', $a$'member' then format('t.%I = $1'$a$, $a$'member' then format('t.%I = any ($1)'$a$);
select pg_temp.patch('public.export_my_data(uuid)', $a$t.workspace_id = $3 and t.%I = $1$a$, $a$t.workspace_id = $3 and t.%I = any ($1)$a$);
select pg_temp.patch('public.export_my_data(uuid)', 'using v_me.id, auth.uid()', 'using public.member_records(v_me.id), auth.uid()');
select pg_temp.patch_all('public.preview_my_erasure(uuid)', 'member_id = v_me.id', 'member_id = any (public.member_records(v_me.id))', 8);
select pg_temp.patch_all('public.retention_member_records(uuid,uuid,text)', 'member_id = p_member_id', 'member_id = any (public.member_records(p_member_id))', 2);
select pg_temp.patch('public.record_rights_request(uuid,uuid,text,text,timestamptz)', 'where id = p_member_id', 'where id = public.member_record_kept(p_member_id)');

-- ── 6. taking it back ────────────────────────────────────────────────────────────────────────────────────────────────

-- Takes the joining [p_joining] back: what moved returns, unless one of those rows was used or changed since. An access that
-- ended stays ended.
create or replace function public.records_separate_v1(p_workspace uuid, p_joining uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text := md5(concat_ws('|', p_workspace, p_joining));
  v_done jsonb;
  j public.record_joinings;
  v_row jsonb;
  v_rule public.member_column_decisions;
  v_now text;
  v_used text[] := '{}';
begin
  perform public.records_join_guard(p_workspace);
  v_done := public.request_begin(p_workspace, p_request_id, 'records_separate', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;
  select * into j from public.record_joinings where id = p_joining and workspace_id = p_workspace;
  if j.id is null then raise exception 'unknown joining' using errcode = 'DKQ06', detail = 'joining_id'; end if;
  -- the records before the joining, in the order the joining takes them
  perform 1 from public.members m where m.workspace_id = p_workspace and m.id in (j.stays_id, j.goes_id) order by m.id for update;
  select * into j from public.record_joinings where id = p_joining for update;
  -- somebody else decides about a person's own records, as with the joining
  if exists (select 1 from public.members m
              where m.id in (j.stays_id, j.goes_id, public.member_record_kept(j.stays_id)) and m.user_id = auth.uid()) then
    perform public.refuse('DKU22', '{"reasons": ["own_record"]}'::jsonb, 'somebody else has to separate your own records');
  end if;
  if j.separated_at is not null then
    perform public.refuse('DKU24', '{"used": ["separated"]}'::jsonb, 'these records are separated already');
  end if;
  for v_row in select value from jsonb_array_elements(j.moved) loop
    -- as with the joining: whoever holds the row may be waiting for the record
    begin
      execute format('select md5(public.record_join_row(to_jsonb(t))::text) from public.%I t where t.id = $1 for update nowait', v_row ->> 'table')
        into v_now using (v_row ->> 'id')::uuid;
    exception when lock_not_available then
      perform public.refuse('DKU23', null, 'one of the records is being changed by somebody else');
    end;
    -- a pass without a number of sessions does not change when it is used
    if v_now is distinct from v_row ->> 'after'
       or (v_row ->> 'table' = 'session_entitlements'
           and exists (select 1 from public.session_entitlement_uses u
                        where u.entitlement_id = (v_row ->> 'id')::uuid and u.created_datetime >= j.joined_at))
       -- a booking does not change when something is agreed on it
       or (v_row ->> 'table' = 'reservations'
           and public.reservation_agreed((v_row ->> 'id')::uuid)) then
      v_used := v_used || (v_row ->> 'table');
    end if;
  end loop;
  if v_used <> '{}' then
    perform public.refuse('DKU24', jsonb_build_object('used', (select jsonb_agg(distinct x) from unnest(v_used) x)),
                          'something that moved was used since');
  end if;
  perform set_config('deskilo.records_joining', 'on', true);
  for v_row in select value from jsonb_array_elements(j.moved) loop
    select * into v_rule from public.member_column_decisions d where d.table_name = v_row ->> 'table' and d.moves_when is not null;
    execute format('update public.%I t set %I = $2 %s where t.id = $1', v_rule.table_name, v_rule.column_name,
                   case v_rule.table_name when 'customer_addresses' then ', default_for_delivery = $3'
                     when 'customer_contacts' then ', preferred = $3' when 'customer_item_codes' then ', preferred = $3'
                     else ', id = case when $3 is null then t.id else t.id end' end)
      using (v_row ->> 'id')::uuid, j.goes_id, coalesce((v_row ->> 'preferred')::boolean, false);
  end loop;
  update public.members set joined_into = null where id = j.goes_id;
  perform set_config('deskilo.records_joining', '', true);
  update public.record_joinings set separated_at = now(), separated_by = public.session_caller_member(p_workspace) where id = j.id;
  return public.request_finish(p_workspace, p_request_id, 'records_separate', v_digest,
           jsonb_build_object('id', j.id, 'stays', j.stays_id, 'goes', j.goes_id, 'returned', jsonb_array_length(j.moved)));
end;
$fn$;
revoke execute on function public.records_separate_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.records_separate_v1(uuid, uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1439);
