<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->
# Configuration matrix

#1290 (T19). **Every piece of workspace-relevant configuration, and every
hardcoded workspace assumption, classified — so the next setting cannot
quietly become "nobody decided whether it travels".**

Verified against master and the development project, 2026-09-16.

## Classes

| | class | template? |
|---|---|---|
| **A** | workspace configuration | if safe |
| **B** | template-carried workspace configuration | yes |
| **C** | product invariant — with the reason | no |
| **D** | personal preference (account or device) | **never** |
| **E** | transactional or member data | **never** |
| **F** | defect — gets its own issue | — |

D and E are never carried by a template. That is not a default; it is the
rule this document exists to keep.

## How to repeat the sweep

The matrix is only true if it can be rebuilt. These are the recipes:

```bash
# Every deployable entity key, from the server rather than from memory.
psql "$DB_URL" -At -c "select jsonb_pretty(public.deployable_entities())"

# Every workspaces column (42 at the time of writing).
psql "$DB_URL" -At -c "select string_agg(column_name, ', ' order by ordinal_position)
                         from information_schema.columns
                        where table_schema='public' and table_name='workspaces'"

# Fixed enums where a workspace might want to define the values.
grep -rn "^enum \|abstract final class .*Colors" lib/ | grep -v '.g.dart'

# Workspace defaults that live as Dart constants.
grep -rn "static const .*defaults\|initialLocation:" lib/
```

## Workspace configuration — the `workspaces` table

42 columns. Six are the system columns (#992, ADR 0018) and are never
configuration.

| setting | home | class | template? | merge policy | issue | test |
|---|---|---|---|---|---|---|
| name | `workspaces.name` | A | no — identity | replace | — | — |
| country_code, currency_code, timezone | `workspaces.*` | A | no — identity | replace | — | `workspace_locale_test` |
| invite_code | `workspaces.invite_code` | A | **never** — a secret | replace | — | — |
| booking_rules (open_weekdays, granularity, horizon, min/max duration, simultaneous, outside_hours_mode, allow_past_bookings, admin_check_out) | `workspaces.booking_rules` jsonb | B | yes | replace whole key | #1274 uses it | `availability_screen_test` |
| desk_opacity | `workspaces.desk_opacity` | B | yes | replace | — | — |
| subscription_levels, billing_rules | `workspaces.*` jsonb | B | yes | replace | #1279 | `fee_band_test` |
| feature_flags | `workspaces.feature_flags` jsonb | B | yes | **merge** (0176, #963) | #1323 | `workspace_feature_test` |
| payment_instructions | `workspaces.payment_instructions` jsonb | B | yes | replace | #1010 | `deployment_test` |
| dunning_rules | `workspaces.dunning_rules` jsonb | B | yes | replace | — | — |
| invoice_pdf_template | `workspaces.invoice_pdf_template` jsonb | B | yes | replace | #548 | `report_designer_test` |
| invoice_legal, vat_regime, vat_id, legal_id, tax_exemption_reason, vat_account | `workspaces.*` | A | **no** — legal identity is the space's own | replace | — | `vat_regime_test`, `italian_flat_rate_choice_test` (the flat-rate regime of an Italian business, `invoice_legal.flat_rate_regime`) |
| address, street, city, postal_code | `workspaces.*` | A | no — identity | replace | — | — |
| accounting_journals | `workspaces.accounting_journals` jsonb | A | **no** — the codes of the business's own accountant, like the VAT account | replace | #3470 | `business_journals_test` |
| default_locale | `workspaces.default_locale` | B | yes | replace | — | `workspace_language_test` |
| paper | `workspaces.paper` | B | yes — empty follows the country; a paper the target's country does not allow leaves the target's own | replace | #3852 | `428_document_paper` |
| document_language_confirmed | `workspaces.document_language_confirmed` | E | never — whether this space's administrator has confirmed the document language 0753 gave it; saving the language sets it | — | #3850 | `415_document_language` |
| invitation_template, invitation_templates | `workspaces.*` | B | yes | replace | — | — |
| lexicon | `workspaces.lexicon` jsonb | B | yes | **merge** — keyed on (locale, key) (0223) | #1277 | `26_workspace_lexicon` |
| branding | `workspaces.branding` jsonb | B | yes | **merge** — keyed on `seed_color` / `office_palette` / `seat_palette` (0246); colours only, the emblem is a storage file | #1289 | `50_workspace_branding` |
| whatsapp_group | `workspace_whatsapp_groups`; `workspaces.whatsapp_group` holds the link of the group marked for older apps | A | never, also not between a space's own twins: a link leads into a group of this one space | keep | #5695 | `18_configuration_merge`, `1466_whatsapp_groups` |
| role_permissions | `workspaces.role_permissions` jsonb | B | yes | replace | #1287 | `roles_screen_test` |
| subscription_vat_rate_id | `workspaces.subscription_vat_rate_id` | B | yes — by natural key | replace | — | — |
| accessory_supplements_since | `workspaces.accessory_supplements_since` | A | no — a date in this space's history | replace | — | — |
| dev_mode | `workspaces.dev_mode` | A | no | replace | #419 | `developer_screen_test` |
| visibility, visibility_set_at | `workspaces.*` | A | **never** — the space's own listing choice; a template must not publish a space | — | 0367 | `152_workspace_visibility_licence` |
| environment, pair_id | `workspaces.*` | C | **never** — which twin this is | — | #1160 | `environment_pairs_test` |
| network_id | `workspaces.network_id` | E | never — the birth record `installation id:local id`, stamped by the host the row was born on | — | #2561 | `262_installation_roles` |
| stock_initialized_at | `workspaces.stock_initialized_at` | E | never — when this business first opened its stock ledger (the old shelf count was imported once, then); written by the server, it is history | — | #4170 | `495_stock_paths` |
| vat_regime_confirmed_at | `workspaces.vat_regime_confirmed_at` | E | never — when the owner last confirmed the VAT regime on its editor; stamped by the server, it is history | — | #3703 | `737_setup_answer_sources` |
| live_since | `workspaces.live_since` | E | never — since when this business was live for the first time; kept by the server, it is history, and a copy starts its own life | — | #5435 | `979_decide_alone_on_test_side` |
| whole_day_counts_two_from | `workspaces.whole_day_counts_two_from` | E | never — the first day that is counted by the time booked on it, so that a whole day uses two half-days; kept by the server for the months before it, and a copy begins with the rule | — | #5801 | `1551_whole_day_money` |
| organisation_id | `workspaces.organisation_id` | E | never — the organisation this business is a house of on this installation, written by the server; its owners set it up again | — | #4004 | `433_organisations` |
| created_by, created_at, id | `workspaces.*` | E | never | — | — | — |
| created_datetime, modified_datetime, company_id, site_id, created_by_user, modified_by_user | system columns | C | never | — | #992 | `system_columns_test` |

## Deployable entities

The keys `deployable_entities()` returns, which is what a deployment
actually moves.

| key | kind | tables / workspace keys | class | note |
|---|---|---|---|---|
| identity | configuration | address, street, postal_code, city, default_locale, paper, vat_regime, vat_id, legal_id, tax_exemption_reason, vat_account, invoice_legal, whatsapp_group | A | legal identity travels between a space's OWN twins, not between spaces. `whatsapp_group` is named here since #1360 and is neither exported nor imported (#5695) |
| vat | master_data | vat_rates, subscription_vat_rate | B | |
| tariffs | master_data | fee_bands, plans, subscription_levels, billing_rules | B | |
| services | master_data | services, item_units | B | |
| packages | master_data | packages | B | |
| credit_products | master_data | credit_products | B | the carnets the space SELLS — name, half-days, price, optional expiry, VAT rate — group `pricing_credits`, `keyed_update` by name (0262). Never `member_credits` or `member_credit_uses`: what somebody bought is a charge on their account and a fact about a person, and a mirror import deactivates a product it does not name rather than deleting it, because the sales point at it (#1271) |
| accessories | master_data | accessories | B | |
| floor_plan | master_data | floor_plan | B | requires accessories, sites |
| sites | master_data | sites | B | |
| booking_rules | configuration | booking_rules, desk_opacity | B | |
| business_kinds | configuration | business_kind, business_more_kinds | B | a business that says what it is keeps it |
| setup_answers | configuration | workspace_setup_journeys | B | arrive as earlier answers to look at; a business that answered for itself keeps its own; never who answered or when |
| business_settings | configuration | business_settings | B | choices and numbers; no text, no amount |
| units | master_data | workspace_units, unit_conversions | B | the business's own units and its own factors between two |
| class_rooms | master_data | session_rooms | B | without the place on the plan |
| activities | master_data | service_categories | B | requires class_rooms; without who teaches |
| passes | master_data | session_entitlement_products | B | requires vat, activities, services; never a sold pass |
| item_groups | master_data | item_groups | B | requires vat, units |
| item_variants | master_data | item_dimensions, item_dimension_values, item_variants | B | requires vat, services |
| expense_categories | master_data | expense_categories | B |  |
| customer_groups | master_data | customer_groups | B |  |
| payment_terms | master_data | payment_term_profiles | B |  |
| charge_codes | master_data | charge_codes | B | requires vat |
| guest_passes | master_data | guest_pass_offers | B | requires vat |
| session_settings | master_data | session_settings | B |  |
| price_rules | master_data | price_rule_lines, price_rule_fallbacks | B | requires vat, passes, class_rooms, floor_plan |
| space_rental | master_data | space_rental_fees | B | requires vat, floor_plan |
| validation_rules | configuration | validation_policies | B | |
| roles | configuration | role_permissions | B | the matrix of the four roles the product decided |
| workspace_roles | configuration | workspace_roles | B | the roles the space invented for itself — key, names per locale, permissions, order — group `roles_access`, `keyed_update` on the role's own key (0251). Never `workspace_role_members`: a grant names a member, members do not travel, and a role that arrives holds NOBODY until an owner assigns it (#1505) |
| payment_instructions | configuration | payment_instructions | B | |
| reminders | configuration | dunning_rules | B | |
| document_design | reports | invoice_pdf_template | B | |
| document_links | configuration | workspace_documents | B | |
| **closure_days** | configuration | closure_days | B | **a mirror import replaces them**, so generated public holidays (#1274) can be removed by a deployment — ADR 0025 |
| invitations | configuration | invitation_template, invitation_templates | B | wording only. `whatsapp_group` was here until #1360, and a template that carried the wording carried the group link with it |
| number_sequences | configuration | number_sequences | B | **format only** — `prefix`, `suffix`, `date_part`, `digits`, `reset`, `gapless`. `period_key` and `next_value` are class E and never exported (#1295) |
| lexicon | configuration | lexicon | B | allow-listed product terminology only, per locale. `keyed_update`, so a template supplying French words cannot delete the German ones a space already wrote |
| branding | configuration | branding | B | the brand seed, the office fills and a curated seat-palette key — group `appearance`, `keyed_update`. Never the emblem (a storage file), never status or environment colours (#1289) |
| field_definitions | configuration | workspace_field_definitions | B | the questions the space asks its members, with their labels in every language, their choices and their rules — group `forms`, `keyed_update` on the question's own key (0250). Never an ANSWER: that is a fact about a person, and the person does not exist in the space a template is applied to. A type change while answers point at the question is a conflict, never a merge (#1288) |
| features | configuration | feature_flags | B | `keyed_update`: in a running business a configuration only switches on what it has on and working, and never switches off; a business that is being made and a deployment take an exact copy (1588, #5862) |

## Tables of a business

Every table with a `workspace_id`, and whether its rows travel with a saved configuration, a deployment and a
configuration file. `goes` names the entity of `deployable_entities()` that carries them, or says that they stay. "Not
yet" marks what a business sets up itself and no entity carries: the package that builds it adds its entity and moves
the row. The designs of the documents are no table: they are one key of `workspaces` and travel as `document_design`.

| tables | goes | why |
|---|---|---|
| accessories | accessories | set up by the business |
| service_categories, service_category_rooms | activities | set up by the business |
| setting_values | business_settings | set up by the business |
| session_rooms | class_rooms | set up by the business |
| closure_days | closure_days | set up by the business |
| credit_products | credit_products | set up by the business |
| workspace_documents | document_links | set up by the business |
| workspace_field_definitions, workspace_field_labels, workspace_field_option_labels, workspace_field_options | field_definitions | set up by the business |
| charging_stations, desks, levels, offices, plan_images, seat_accessories, seats | floor_plan | set up by the business |
| number_sequences | number_sequences | set up by the business |
| packages | packages | set up by the business |
| session_entitlement_products | passes | set up by the business |
| charge_codes | charge_codes | set up by the business; without its amount in another currency it is switched off |
| customer_groups | customer_groups | set up by the business; who belongs to one stays |
| expense_categories | expense_categories | set up by the business; the tax rates only within the country |
| guest_pass_offers | guest_passes | set up by the business; the passes that were sold stay |
| item_groups | item_groups | set up by the business; the place in the store, the deposit, the label and what a till shows of it stay |
| item_dimension_values, item_dimensions, item_variant_values, item_variants | item_variants | set up by the business; where a variant stands stays |
| payment_term_profiles | payment_terms | set up by the business |
| price_rule_fallbacks, price_rule_lines | price_rules | set up by the business; a price agreed for one teacher stays, and a place is named by its path in the plan |
| session_settings | session_settings | set up by the business |
| space_rental_fees | space_rental | set up by the business |
| item_units, services | services | set up by the business; a factor counts pieces of the unit the goods are kept in |
| workspace_setup_journeys | setup_answers | set up by the business |
| sites | sites | set up by the business |
| fee_bands | tariffs | set up by the business |
| unit_conversions, workspace_units | units | set up by the business |
| validation_policies | validation_rules | set up by the business |
| vat_rates | vat | set up by the business |
| workspace_roles | workspace_roles | set up by the business |
| conversation_whatsapp_groups | stays | which WhatsApp group a conversation of this one business goes on in; neither of the two travels |
| workspace_whatsapp_group_marks, workspace_whatsapp_group_roles, workspace_whatsapp_groups, workspace_whatsapp_links_replaced | stays | an invitation leads into a WhatsApp group of this one business, and what a person says of it is their own |
| account_field_audience_spaces, billing_access_grants, billing_parties, billing_party_link_codes, billing_party_link_decisions, billing_party_links, conversations, invitations, managed_identities, member_absences, member_badges, member_credit_uses, member_credits, member_notes, member_period_terms, member_term_changes, members, people_told_apart, quota_extensions, record_joinings, resource_favorites, resource_ratings, retired_invite_codes, workspace_application_messages, workspace_applications, workspace_favorites, workspace_ratings, workspace_role_members | stays | people, their accounts, their terms and their messages |
| customer_addresses, customer_contacts, customer_item_codes, customer_vat_numbers, lease_places, lease_settlements, lease_terms, party_link_decisions, party_links, premises_leases, supplier_bank_revisions, supplier_contact_roles, supplier_contacts, supplier_item_mappings, supplier_review_candidates, suppliers | stays | customers, suppliers and what was agreed with one of them |
| client_record_assignments, client_record_consents, client_record_disposals, client_record_exports, client_record_holds, client_record_note_revisions, client_record_reads, client_records, data_access_log, platform_access_log, privacy_data_stores, realtime_deletions, retention_holds, rights_requests, workspace_field_retention_holds | stays | records about a person, who read them, and the holds and requests about them |
| customer_order_invoicings, customer_order_payments, customer_order_revisions, customer_order_ship_dates, customer_orders, customer_quote_conversions, customer_quote_decisions, customer_quote_deposits, customer_quote_revisions, customer_quotes, freelance_projects, goods_again_credited, goods_deliveries, goods_delivery_line_codes, goods_delivery_lines, goods_delivery_movements, goods_home_vat_records, goods_proof_records, interworkspace_changes, interworkspace_deliveries, interworkspace_orders, price_negotiations, project_entries, project_milestone_changes, project_milestones, project_task_links, project_tasks, sales_policy_overrides, service_fulfilment_invoice_links, service_fulfilment_transitions, service_fulfilments, standalone_invoice_drafts | stays | sales work of this business: quotes, orders, deliveries and projects |
| billing_refusals, billing_runs, credit_note_refunds, document_exchange_rates, einvoice_deliveries, einvoice_inbox, einvoice_receive_states, financial_command_receipts, invoice_dunning_holds, invoice_email_sends, invoice_issue_notices, invoice_line_tracks, invoice_link_deliveries, invoice_match_history, invoice_match_payments, invoice_matches, invoice_maturities, invoice_originals, invoice_reminders, invoice_transmission_artifacts, invoice_transmissions, invoices, ledger_charge_moves, ledger_credit_moves, ledger_entries, outgoing_payments, payment_adjustment_answers, payment_adjustments, payment_intents, payment_reconciliation_checks, payment_reconciliation_runs, payment_reconciliation_state, provider_payouts, provider_settlement_costs, provider_settlement_polls, provider_settlement_reviews, reminder_attempts, reminder_email_sends, reminder_intents, reservation_charges, usage_records | stays | invoices, payments and reminders: business records with numbers already used |
| bank_line_closures, bank_line_customer_payments, bank_line_entries, bank_line_links, bank_line_pairs, bank_line_payment_reversals, bank_line_payments, bank_line_receipts, bank_line_recorded_parts, bank_line_reopenings, bank_line_unlinks, bank_line_unmatches, bank_line_unreconciliations, bank_statement_lines, bank_statements | stays | the statements of an account and what was matched to them |
| accounting_connections, accounting_deliveries, accounting_export_profiles, accounting_maps, bank_accounts, book_accounts, book_exports, book_mappings, book_periods, book_profiles, einvoice_credentials, kiosk_devices, national_channel_acceptances, national_channel_authorisations, payment_credentials, provider_fee_kinds, purchase_order_mail_settings, vat_filing_profiles, workspace_licences | stays | an account, a connection, a device or a licence of this business; the other one connects its own |
| workspace_clocks, workspace_clock_changes, workspace_clock_days | stays | the date this one test business stands on, who chose it, and which jobs ran for its days; a copy of its settings has real time |
| business_moves, record_origins | stays | from which server this one business came and which record came with which move, so that a reference of the old server finds it; a copy of its settings came from nowhere |
| moved_people, moved_people_places, moved_rows_waiting | stays | who the sign-ins of the old server were, where they stood and what waits for them: persons of this one business, read by nobody who is signed in |
| business_move_before, business_move_owner_codes, business_move_undone | stays | the codes the owner made for the people of this one business after its move, how a record was before somebody came for it, and which memberships ended again |
| business_late_payments | stays | what a payment provider still said on this server of a business that had left it; the owner compares it with the new books |
| businesses_at_rest | stays | says that this one business rests on this server; the operator puts it to rest and wakes it |
| shown_businesses | stays | says that visitors may look at this one made-up business, and through whose eyes; the operator of this server shows it and takes it away |
| business_inbox, business_outbox, remote_business_links, remote_link_handshakes, remote_link_invitations, remote_orders, trade_businesses | stays | the connections of this one business with businesses on other servers, their keys, the orders between them and what was sent and received; the other one makes its own, and a copy never answers for the original |
| hmrc_submissions, small_business_till_told, tax_exemption_certificates, vat_declarations, vat_return_entries, verifactu_records, workspace_vat_statuses | stays | the law of a country and what was declared under it |
| counter_cash_entries, counter_day_closes, counter_discount_approvals, counter_evidence, counter_exemptions, counter_fiscal_exports, counter_goods_short, counter_grand_totals, counter_journal_entries, counter_journal_keys, counter_journal_tries, counter_offline_sales, counter_payment_reversals, counter_receipt_copies, counter_receipt_lines, counter_receipts, counter_refunds, counter_second_person_approvals, counter_tenders, counter_till_sessions, counter_tills, counter_tse_clients, counter_tse_connections, counter_tse_outages, counter_tse_reopenings, counter_tse_transactions, till_terminal_codes, till_terminal_leases, till_terminals, till_bill_payments, till_card_matches, till_deposit_matches | stays | tills, their sales, their signatures and their devices |
| expense_occurrences, expense_repartitions, expense_schedules, purchase_commitment_matches, purchase_documents, purchase_lines, purchase_obligations, purchase_order_counters, purchase_order_lines, purchase_order_receipt_lines, purchase_order_receipts, purchase_order_sends, purchase_orders, purchase_requests, purchase_settlement_allocations, purchase_sources, purchase_supplier_credits, purchase_supplier_refunds | stays | purchases and expenses that were made |
| asset_valuation_batches, asset_valuation_rows, item_group_history, stock_balances, stock_count_plans, stock_count_task_lines, stock_count_tasks, stock_counts, stock_handling_unit_lines, stock_handling_unit_pieces, stock_handling_units, stock_locations, stock_lot_vat_changes, stock_lots, stock_movement_handling_units, stock_movement_units, stock_movements, stock_receipt_allocations, stock_reorder_points, stock_repack_lines, stock_repacks, stock_returns, stock_reversals, stock_tagged_units, stock_tags, stock_transfer_lines, stock_transfers, take_on_batches, take_on_row_remarks, take_on_rows, workspace_assets | stays | what stands in the store and what moved: things, counts and lots of this business |
| guest_participations, guest_passes, level_sites, opening_hours_history, reservation_origins, reservation_requests, reservation_target_history, reservations, room_rentals, seat_history, space_inquiries | stays | bookings, enquiries and what was so before |
| class_guest_keys, class_listings, class_public_workspaces, class_teacher_opt_ins, service_category_practitioners, session_bookings, session_change_sets, session_course_series, session_deposits, session_enrolments, session_entitlement_freezes, session_entitlement_uses, session_entitlements, session_entry_leaders, session_fee_lines, session_fee_statements, session_join_requests, session_leaders, session_notes, session_notice_attempts, session_notice_choices, session_notice_deliveries, session_notices, session_place_purchases, session_requests, session_room_hire_charges, session_room_hires, session_room_reservations, session_rule_versions, session_sale_allocations, session_subscription_changes, session_subscription_periods, session_subscriptions, session_teacher_placements, session_timetable_entries, session_timetable_exceptions, session_withdrawal_notices, session_withdrawal_steps, sessions | stays | classes that were planned, booked, sold or taught, and the wishes about them |
| employee_bank_revisions, employment_terms, session_fee_rules, session_practitioner_accounts, session_practitioner_billing_customers, session_practitioner_engagement_hours, session_practitioner_engagement_members, session_practitioner_engagement_rooms, session_practitioner_engagement_services, session_practitioner_engagement_suppliers, session_practitioner_engagements, session_practitioner_hours, session_practitioner_services, session_practitioner_travel, session_practitioners | stays | teachers and staff: who they are, what they teach and what they earn; a class arrives with the need to choose its teacher |
| analytics_history, badge_auth_attempts, bi_export_evidence, capability_states, command_request, configuration_choice_events, configuration_row_origins, deployments, event_decisions, events, provenance_envelopes, public_availability_reads, readiness_acknowledgements, sample_data_batches, sample_data_records, setup_step_drafts, setup_step_timings, workspace_recovery_evidence, workspace_template_applications | stays | what happened here: decisions, evidence, counters and drafts of this installation |
| mcp_action_confirmations, mcp_connection_scopes, mcp_idempotency, mcp_usage, workspace_mcp_policies, workspace_mcp_policy_revisions | stays | what an assistant may do here and did: each business decides that for itself |
| organisation_houses, public_workspace_cards, workspace_public_pages | stays | what the business shows of itself and the businesses it belongs to: name, place, pictures and texts of its own |
| workspace_field_value_options, workspace_field_values | stays | values that were entered in the own fields: they belong to the records |
| plans | stays | retired: tariffs are fee bands, and no configuration brings a plan |
| session_room_kinds | stays | made again here by the rooms and services that arrive: each names its kind |
| counter_cash_reasons, till_categories, till_layouts | stays | the account of a cash reason in the books is a row of book_mappings, set in the reason's sheet; not yet: comes with the arrangement of the till; a layout names tills and items by id |
| item_codes | stays | the codes printed on the goods of this business |
| item_composition_parts, item_compositions | stays | what goods are made of here, with the day it holds from; a revision is never written again |
| bi_cost_allocation_rules, bi_views | stays | written by a person, and may name purchases, people and places by id |
| retention_policies | stays | the law of the country and what this business decided about its records |
| room_rental_audience, room_rental_fees | stays | part of a room this business hires from one supplier, for the days of that hire |

## Field-level dispositions (#1655)

The rows above classify columns and entities; what becomes of ONE field is
`lib/features/workspace/domain/template_field_registry.dart` — one record
per stable path (`workspace.<column>.<key>`, `tables.<table>[].<column>`,
`floor_plan[]…`, `template.<meta>`): portability when present (literal /
target-local binding / reference / unsupported on this version / never,
with the reason), what an absent value means (inherit / product default /
registry default at its revision / required), bounds, natural key,
dependencies and bindings. `test/lint/template_coverage_test.dart` holds
every feature, permission, policy column, exported table column,
client-written JSON key, `workspaces` column and entity to a record there.

## Settings of one link — class E, never carried

What a business settles with one linked partner stands at that link, is set
there by whoever writes its orders, and goes with no template.

| setting | home | class |
|---|---|---|
| what comes in is taken over by itself | `party_links.auto_accept`, `billing_party_links.auto_accept`; off at first | E |
| up to how many percent, and up to which amount, a change is taken over by itself | `party_links` and `billing_party_links`: `auto_limit_percent`, `auto_limit_cents`; none at first, so every change asks. A link that was switched on before the limit existed starts at 0 % | E |
| a linked supplier is told that an invoice was refused, with the reason and the day, and whether it was opened | `party_links.tells_refusals_since`; null at first, so nothing is told; it counts from the moment it is switched on. Set at the link by whoever answers the inbox of bills | E |

## Personal preferences — class D, never carried

The issue's earlier text said regional formats were per device. They are
not: they are per person, server-side, and cross-workspace.

| setting | home | class |
|---|---|---|
| regional formats | `profiles.format_locale`, `profiles.clock`, `profiles.time_zone_mode` | D |
| app language | `profiles.preferred_locale` + device override (`LocaleController`) | D |
| theme mode | device prefs (`lib/core/theme/theme_controller.dart`) | D |
| navigation style | `lib/core/navigation/navigation_style.dart` | D |
| default booking period | device prefs keyed by workspace (`lib/features/reservations/providers/default_period_controller.dart`) | D — workspace fallback proposed in #1294 |
| dismissed help hints, help-tip rotation | device prefs | D |

## Hardcoded assumptions

| assumption | evidence | class | issue |
|---|---|---|---|
| four fixed roles | `lib/features/workspace/domain/workspace_permission.dart:96` — `enum PermissionRole { owner, coOwner, admin, member }` | F | #1287 |
| no workspace-defined fields | none exist | F | #1288 |
| office colours are an index into a compiled palette of 8 | `lib/core/theme/office_colors.dart:7` — `OfficeColors.palette` | A per office; palette is F | #1289 |
| seat-state colours are compiled | `lib/core/theme/seat_state_colors.dart:19` | C — they mean a state, not a taste | — |
| brand colour and emblem are compiled | `_burntOrange`, no emblem | F | #1289 |
| landing destination | `lib/app/router.dart:139` — `initialLocation: '/reserve'` | C today, candidate A | #1306 |
| working-hours fallback | `lib/core/time/work_hours.dart` — `WorkHours.defaults` | **C, legitimate** — a fallback for "unset"; the configuration is `booking_rules` | — |
| every member has a subscription | `members.subscription_pct` default 100, `coalesce(…, 100)` in SQL | F | #1294, #1279 |
| new-member overage policy | `members.overage_policy` default `'blocked'`; no workspace default | F | #1294 |
| ~~number sequences do not travel~~ | fixed: entity `number_sequences`, `keyed_update` on `journal`, format columns only | — | #1295, 0220 |
| a template is a floor plan | `WorkspaceTemplate.counts`, `libraryCounts` | F | #1276 |

## Gaps this sweep found

- ~~**`whatsapp_group` travels with `invitations`.**~~ Closed by #1360:
  moved to `identity`, which is where the class-A keys live and which
  only travels between a space's own twins. Dropping it outright would
  have made it the one class-A key that could not follow a space to its
  own production twin. `18_configuration_merge.sql` now asserts both the
  instance and the rule — no entity but `identity` may carry a key that
  names one particular space.
- Everything else already has one: #1287, #1288, #1289, #1294, #1295,
  #1276.

## The lint

`test/lint/configuration_classification_test.dart` (S2) fails when any
`workspaces` column or any `deployable_entities()` key has no row above.
It reads both from the migrations rather than from a live database — the
way `privacy_claims_test` reads its SQL — because a lint that needs a
connection is a lint that gets skipped.

Three shapes it has to know about, each of which would otherwise let a
setting through unclassified:

- many `alter table public.workspaces` statements put the table on one
  line and the column on the next, so the parser reads whole statements;
  a single-line pattern finds five of the twenty-eight;
- the six system columns (#992) are never named in a `workspaces`
  statement at all — `ensure_system_columns()` adds them to every table;
- `deployable_entities()` is defined twice (0186, then 0219), and only
  the later definition is the one in force.

It is proven red: a throwaway migration adding an unclassified column and
a nineteenth entity key makes it name both and fail.

The sweep recipes above remain how to rebuild this document by hand when
the classification itself — as opposed to its completeness — needs
revisiting.
