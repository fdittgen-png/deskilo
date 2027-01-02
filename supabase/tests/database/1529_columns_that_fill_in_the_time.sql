-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1529: a column that fills in the time by itself takes the time of the server. For a test business on a chosen date that is the wrong
-- one wherever the column is a date of the business, so each such column is sorted: evidence, or a date of the business: a trigger puts
-- business_now into it, or branch 4 will. The two evidence columns of every table are not asked. Rolled back.
begin;
select no_plan();
create temp table sorted (kind text, columns text);
insert into sorted values
('the business, by its trigger',
  'book_exports.exported_at book_periods.closed_at client_record_assignments.assigned_at client_record_consents.effective_at client_record_holds.placed_at client_record_note_revisions.written_at client_records.created_at counter_journal_entries.occurred_at counter_payment_reversals.reversed_at counter_till_sessions.opened_at
   customer_order_invoicings.invoiced_at customer_quote_conversions.converted_at customer_quote_decisions.recorded_at customer_quote_deposits.asked_at event_decisions.decided_at events.created_at
   expense_occurrences.created_at goods_deliveries.delivered_at goods_home_vat_records.recorded_at goods_proof_records.recorded_at guest_passes.sold_at
   guest_participations.requested_at interworkspace_changes.made_at interworkspace_orders.proposed_at invoice_dunning_holds.placed_at invoice_link_deliveries.delivered_at
   invoice_match_history.at invoice_match_payments.matched_at invoice_matches.matched_at invoice_reminders.sent_at invoices.issued_at
   ledger_credit_moves.moved_at ledger_entries.created_at member_credit_uses.created_at member_credits.purchased_at member_term_changes.released_at members.joined_at payment_adjustment_answers.said_at price_negotiations.created_at
   analytics_history.since quota_extensions.created_at session_practitioner_accounts.linked_at remote_orders.acted_at reservations.created_at retention_holds.placed_at service_fulfilment_transitions.occurred_at session_notices.due_at session_sale_allocations.written_at session_teacher_placements.placed_at session_withdrawal_notices.received_at
   setting_values.valid_from stock_repacks.made_at take_on_batches.brought_at usage_records.created_at vat_declarations.created_at workspace_recovery_evidence.recorded_at'),
-- set_tax_exemption_certificate always hands in the day of the business
('the business, always handed in', 'tax_exemption_certificates.valid_from'),
-- Three that look like a day of the business and are not: member_notes.created_at and space_inquiries.created_at are messages between people,
-- in one order with those of the same person's other businesses and with when they were read; member_badges.created_at is when a badge began
-- to open doors, beside its attempts and its end. A party_links.requested_at is agreed between two businesses, of which only one may stand on
-- a chosen date: real, as its answer, its end and the same request to a customer (billing_party_links).
('evidence',
  'accessories.created_at account_badge_pins.pin_set_at account_conversations.updated_at account_group_members.joined_at
   account_group_messages.created_at account_groups.created_at account_groups.last_message_at account_messages.created_at
   account_public_profiles.published_at account_whatsapp_shares.since badge_auth_attempts.attempted_at bank_statements.imported_at
   billing_access_grants.expires_at billing_access_grants.invited_at billing_party_link_codes.created_at billing_party_links.requested_at
   billing_refusals.first_at billing_refusals.last_at business_departures.agreed_at business_move_before.came_at
   business_move_undone.ended_at business_moves.moved_at business_outbox.next_attempt_at business_places.made_at businesses_at_rest.rested_at
   capability_states.changed_at charging_stations.created_at
   client_record_disposals.disposed_at client_record_exports.exported_at
   client_record_reads.read_at closure_days.created_at conversation_participants.joined_at conversations.created_at
   conversations.last_message_at counter_discount_approvals.decided_at counter_evidence.recorded_at counter_exemptions.granted_at
   counter_fiscal_exports.exported_at counter_journal_keys.created_at counter_second_person_approvals.decided_at counter_tse_reopenings.decided_at
   credit_products.created_at data_access_log.at database_administrators.granted_at database_authority_audit.at deployments.created_at
   deskilo_schema_version.updated_at desks.created_at einvoice_credentials.updated_at einvoice_deliveries.arrived_at employee_bank_revisions.changed_at
   employment_terms.changed_at enrolled_installations.enrolled_at expense_repartitions.created_at expense_schedules.created_at
   federation_inbox_receipts.received_at federation_keys.created_at guest_participation_audit.at identity_bindings.bound_at
   identity_status_assertions.received_at instance_delegates.granted_at instance_notices.created_at instance_owner_claims.created_at
   invitations.created_at invitations.expires_at invoice_dunning_holds.created_at invoice_issue_notices.queued_at invoice_maturities.created_at
   invoice_transmissions.sent_at kiosk_devices.enrolled_at levels.created_at look_scenarios.saved_at maintenance_runs.finished_at mcp_action_confirmations.created_at
   mcp_connection_preparations.created_at mcp_connection_preparations.expires_at mcp_connection_scopes.consented_at mcp_connections.created_at
   mcp_eligibility_grants.decided_at mcp_eligibility_requests.requested_at mcp_endpoint_probes.requested_at mcp_idempotency.created_at
   mcp_usage.created_at me_calendar_feeds.made_at member_badges.created_at member_notes.created_at membership_facts.received_at
   membership_snapshot_pages.received_at message_events.created_at message_reactions.created_at message_stars.created_at
   national_channel_authorisations.recorded_at offices.created_at packages.created_at party_links.requested_at payment_adjustments.first_reported_at
   payment_adjustments.last_reported_at payment_credentials.updated_at
   payment_intents.created_at payment_reconciliation_runs.finished_at plan_images.created_at plans.created_at platform_access_log.at
   platform_admins.added_at presence.last_seen_at privacy_notice_acknowledgments.acknowledged_at privacy_notice_acknowledgments.created_at
   privacy_notices.created_at privacy_notices.published_at profiles.created_at profiles.updated_at provenance_envelopes.produced_at
   provider_fee_kinds.chosen_at provider_settlement_reviews.first_reported_at provider_settlement_reviews.last_reported_at
   public_workspace_cards.updated_at push_endpoints.created_at readiness_acknowledgements.acknowledged_at realtime_deletions.signalled_at
   record_joinings.joined_at reminder_attempts.at reminder_attempts.created_at reminder_intents.created_at reminder_intents.prepared_at
   reservation_origins.created_at reservation_requests.claimed_at reservation_target_history.recorded_at
   retired_invite_codes.retired_at rights_requests.created_at rights_requests.received_at sample_data_batches.created_at seat_accessories.created_at
   seats.created_at services.created_at session_notice_attempts.at setup_step_drafts.updated_at shown_businesses.shown_at
   setup_step_timings.recorded_at sites.created_at space_inquiries.created_at space_inquiries.last_message_at space_inquiry_messages.created_at
   supplier_bank_revisions.changed_at till_terminal_leases.requested_at till_terminals.claimed_at trace_reports.reported_at
   trace_timings.reported_at vat_rates.created_at workspace_application_messages.created_at workspace_clock_changes.changed_at workspace_clocks.moved_at
   workspace_clocks.set_at workspace_creation_requests.claimed_at workspace_documents.created_at workspace_field_definitions.created_at
   workspace_field_retention_holds.created_at workspace_field_values.created_at workspace_mcp_policy_revisions.saved_at
   workspace_role_members.created_at workspace_roles.created_at workspace_setup_journeys.updated_at
   workspace_template_applications.applied_at workspaces.created_at');
create temp view known as select s.kind, c as col from sorted s, regexp_split_to_table(s.columns, '\s+') c;
create temp view found as
  select c.relname || '.' || a.attname as col from pg_attrdef d join pg_class c on c.oid = d.adrelid join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
     where c.relnamespace = 'public'::regnamespace and a.attname not in ('created_datetime', 'modified_datetime')
       and pg_get_expr(d.adbin, d.adrelid) ~* '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp|workspace_today|business_now)\(|\m(current|local)_?(date|time)';
create function pg_temp.unsorted() returns text language sql as $f$ select coalesce(string_agg(col, ' ' order by col collate "C"), '') from found where col not in (select k.col from known k) $f$;

select is(pg_temp.unsorted(), '', 'each column that fills in the time is sorted: name it here as evidence, or fill it with public.business_now(<business>) when it is a date of the business');
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from known where col not in (select f.col from found f)), '', 'and a column that no longer does it has left the list');
select is((select count(*)::int from known), (select count(distinct col)::int from known), 'no column is sorted twice');
select is((select count(*)::int from known where kind like 'the business, branch%'), 0, 'no column waits for the date of the business any more');
select is((select string_agg(col, ' ' order by col collate "C") from known where kind = 'the business, by its trigger'),
  (select string_agg(c.relname || '.' || a, ' ' order by (c.relname || '.' || a) collate "C") from pg_trigger t join pg_class c on c.oid = t.tgrelid,
     regexp_split_to_table(rtrim(encode(t.tgargs, 'escape'), '\000'), '\\000') a where t.tgfoid = 'public.business_time_stamp'::regproc),
  'each of the columns has the trigger that puts the time of the business into it');
-- a decision learns its business in a trigger from its event: only there the moment is asked for afterwards
select is((select string_agg(c.relname, ' ' order by c.relname) from pg_class c where exists (select 1 from pg_trigger t where t.tgrelid = c.oid and t.tgname = 'a0_business_time')
   and (select min(t.tgname::text collate "C") from pg_trigger t where t.tgrelid = c.oid and not t.tgisinternal) <> 'a0_business_time'), null,
  'and it comes before every other trigger of its table, which read the date of the row');
select is((select string_agg(p.proname, ' ' order by p.proname) from pg_proc p where p.pronamespace = 'public'::regnamespace and not p.prosecdef
   and p.prosrc ~ 'business_(now|country_day)\(' and has_function_privilege('authenticated', p.oid, 'execute')), null, 'what a person may call directly asks for the time of a business with the rights of the server');
-- the rule sees what it is for
-- utc-date: planted, to be found
create table public.zz_planted (at timestamptz default now(), day date default current_date, made timestamptz default clock_timestamp(), plain timestamptz, created_datetime timestamptz default now());
select is(pg_temp.unsorted(), 'zz_planted.at zz_planted.day zz_planted.made', 'a new column with the time of the server is found, in each way of writing it; one that is given its time is not');
select * from finish();
rollback;
