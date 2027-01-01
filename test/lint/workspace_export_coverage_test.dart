// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1310 S2 — every table a workspace owns is either in the export or
// exempt on the record.
//
// The workspace Excel export (#395) writes eleven tabs. The schema has
// forty-five tables carrying a `workspace_id`. Nothing said which of
// the rest were a deliberate omission and which were simply never
// considered, and no test would have noticed a forty-sixth arriving.
//
// An operator's export is their copy of their own space. What it leaves
// out has to be an argument rather than an accident — so each exclusion
// below carries its reason, and a new workspace-scoped table with no
// decision fails this test.
//
// The same shape as `gdpr_export_coverage_test` (#1238), which asks the
// same question of the member's subject-access export.

import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/workspace/domain/workspace_excel.dart';
import 'package:deskilo/features/workspace/domain/workspace_export_sources.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';
import 'export_schema.dart';
import 'lint_sources.dart';

/// Every `public.<table>` in the migrations that carries a
/// `workspace_id` column — read from the migrations rather than a live
/// database, because CI has the files and not the project.
Set<String> _workspaceScopedTables() {
  final files = sqlFiles('supabase/migrations');

  final create = RegExp(
    r'create table (?:if not exists )?public\.(\w+)\s*\((.*?)\n\);',
    dotAll: true,
  );
  // `alter table … add column workspace_id` — a table can gain the
  // column long after it was created.
  final added = RegExp(
    r'alter table (?:only )?public\.(\w+)[^;]{0,200}?'
    r'add column (?:if not exists )?workspace_id',
    caseSensitive: false,
  );

  final scoped = <String>{};
  final dropped = <String>{};
  for (final f in files) {
    if (!f.path.endsWith('.sql')) continue;
    final sql = f.readAsStringSync();
    for (final m in create.allMatches(sql)) {
      if (m.group(2)!.contains('workspace_id')) scoped.add(m.group(1)!);
    }
    for (final m in added.allMatches(sql)) {
      scoped.add(m.group(1)!);
    }
    for (final m in RegExp(r'drop table (?:if exists )?public\.(\w+)')
        .allMatches(sql)) {
      dropped.add(m.group(1)!);
    }
  }
  return scoped.difference(dropped);
}

/// The tables the workbook writes — read from the workbook's own
/// declaration (#2859), so the lint and the builder cannot disagree.
final Set<String> _exported = {
  for (final s in workspaceExportSources) s.table,
};

/// Workspace-scoped tables the export does NOT carry, and why each is
/// right to leave out.
///
/// Deleting a line here without exporting the table is how an export
/// quietly becomes partial, so each one is an argument somebody has to
/// disagree with in review.
const Map<String, String> _notExported = {
  'shown_businesses': 'that the operator of this server shows the business to visitors, and through whose eyes: a state of this server, which a copy must not carry',
  'businesses_at_rest': 'that the operator of the server put the business to rest, why, and their own note: a state of this server, which nobody in the business reads and a copy must not carry',
  'business_late_payments': 'what a payment provider still said on this server of a business that had left: the owner reads it on the page of the move, and the payments themselves are in the books of the new server',
  'counter_journal_tries': 'which entries of the till journal the server could not sign yet, and when it last tried: whose turn is next on this server, and empty once they are signed. The entries themselves are exported whole',
  'business_moves': 'from which server the business came to this one, and when: written by the move alone; a copy of the business carries it on, a workbook has no use for it',
  'record_origins': 'which record came with which move, so that a reference of the old server still finds it: ids only, written by the move and carried on by the next copy of the business',
  'business_move_owner_codes': 'the prints of the codes the owner made after a move: keys to a membership, each good for seven days',
  'business_move_before': 'how a member record and a profile were before somebody came with a code, kept thirty days to undo it and read by nobody who is signed in',
  'business_move_undone': 'which memberships the owner ended after a move: the owner reads them with the reason on the page of the move',
  'moved_people': 'who the sign-ins of the old server were: it names persons and is read by nobody who is signed in. A copy of the business carries it on',
  'moved_people_places': 'in which fields a sign-in of the old server stood: the server\'s own list for giving a person their fields back, read by nobody who is signed in',
  'moved_rows_waiting': 'rows that wait until their person confirms who they are on this server, such as favourites: read by nobody who is signed in, and written back when the person is there',
  'business_inbox': 'the messages of businesses on other servers as they arrived, with what was answered: transport, kept to recognise a repeat. What a message did is in the records it changed',
  'business_outbox': 'the messages that wait for businesses on other servers: transport, each signed when it is sent. What it is about is in the records it was made from',
  'remote_business_links': 'a connection with a business on another server: it names keys kept in Vault and is authority, so a copy must not claim a connection the copy never made. The customer or supplier it belongs to is exported',
  'remote_link_handshakes': 'the keys of a connection while both sides agree to them: random numbers and the ids of secrets in Vault, gone once both agreed',
  'remote_link_invitations': 'an open invitation to a business on another server: whoever holds its text may use it once, so nothing of it leaves the server',
  'trade_businesses': 'the lasting id of this one business towards businesses on other servers: a copy that carried it would answer for the original',
  'workspace_whatsapp_group_marks': 'what one person said of a WhatsApp group, for themselves: that they are in it, or that its link does not work. Those who manage the groups '
      'are told how many said so and never who; a person\'s own export carries their rows',
  'workspace_whatsapp_links_replaced': 'the codes of links that were replaced: it only keeps a page opened earlier from bringing one back, and none of them is the link of a group',
  'workspace_template_audiences':
      'whom a configuration is shared with: a permission, naming another business or the organisation, that holds only while the link or the '
          'house stands here; taken elsewhere it would open nothing',
  'configuration_row_origins':
      'which row a saved configuration became here: keys and copies of values whose rows are exported themselves; it only keeps a second application from doubling them',
  'take_on_row_remarks':
      'what one reader alone is told about a line of a file: ids of records that are exported themselves, found again by the next check',
  'interworkspace_changes': 'a change of an order of two linked businesses, with the terms of both: a row names the document of the other business, which neither side may read. '
      'What was agreed is in each side\'s own sales order and purchase order, which are exported whole with their tables',
  'interworkspace_deliveries': 'what the seller of an order of two linked businesses says it delivered, kept with the buyer: a row names the seller\'s own delivery, which the buyer '
      'may not read. What arrived is in the buyer\'s own purchase order and receipts, which are exported whole with their tables',
  'billing_runs': 'the day through which the run that issues invoices by itself has looked: a state of this installation; '
      'another space starts on its own first day and makes up nothing',
  'billing_refusals': 'what a run could not issue yet, written again by every run and gone when it is issued: the next '
      'night run says it anew',
  'interworkspace_orders': 'one order of two linked businesses: a row names the document of the other business too, which neither side may read. Each side\'s own quote, '
      'sales order and purchase order are exported whole with their tables',
  'member_absences': 'when a member is away and why: read through absences_v1, and the kind only by the person and whoever decides; a person\'s own export carries their rows',
  'client_records': 'a client\'s record: handed over by client_record_export_v1, for one client, with a reason, and recorded; never written into a workbook, which would carry it past the readers that record who read',
  'client_record_note_revisions': 'a client\'s record: handed over by client_record_export_v1, for one client, with a reason, and recorded; never written into a workbook, which would carry it past the readers that record who read',
  'client_record_consents': 'a client\'s record: handed over by client_record_export_v1, for one client, with a reason, and recorded; never written into a workbook, which would carry it past the readers that record who read',
  'client_record_assignments': 'a client\'s record: handed over by client_record_export_v1, for one client, with a reason, and recorded; never written into a workbook, which would carry it past the readers that record who read',
  'client_record_reads': 'who read a client\'s record: the list is client_record_reads_v1\'s, for whoever holds auditClientRecords; the export of a client\'s record (client_record_export_v1) names the list as left out, and the person\'s own export carries it',
  'class_teacher_opt_ins': 'a teacher\'s consent to be listed in the class directory (#4993): it names a sign-in account of this installation, which a workbook of one business does not carry; the teacher\'s own export (export_my_data, #4997) returns it to them',
  'class_guest_keys': 'the key that links a sign-in account to a guest\'s roster entry (#4993): an account id of this installation, private by design and never part of a workbook; the guest\'s member record and bookings are exported, and their own export says a key exists (#4997)',
  'session_teacher_placements': 'who put the teacher of an appointment there, and when: an account id of this installation, kept for the server\'s own rule on client records; the appointment and its leaders are exported (sessions, session_leaders)',
  'session_sale_allocations': 'which share of a sale each place in a class took: worked out by the server from the invoices, the counter sales and the uses of passes, which are exported themselves; read as the amounts of the classes',
  'session_practitioner_accounts': 'who linked a teacher to their account, and when: an account id of this installation, kept for the server\'s own rule on client records; the teacher and the member they are linked to are exported (session_practitioners)',
  'public_availability_reads': 'how often the business was asked whether it has room, per minute (#2833): counters the availability read keeps two minutes to limit itself, nothing the business stated or decided',
  'space_rental_fees': 'a place\'s rental prices (#4690): a few prices the business sets again on the office or level, or on Master data; every rental booked is exported as a booking with its frozen charge (reservation_charges) and the customer\'s ledger entry',
  'price_rule_lines': 'a place\'s rate card (#4720): the prices a business sets again on the level, office, table or seat; every rental booked is exported as a booking with its frozen charge (reservation_charges) and the customer\'s ledger entry',
  'price_rule_fallbacks': 'whether a place takes its parent\'s rate card (#4720): a switch the business sets again on the place\'s card, with its prices',
  'counter_tse_connections': 'a business\'s connection to its cloud TSE (#4369): the TSS id of this installation\'s provider account, its secrets kept in Vault, which must never leave in a workbook; a space connects its own TSE again',
  'counter_tse_clients': 'the TSE client each till signs with (#4369): an id registered at the provider for this installation\'s tills, which a workbook of one business does not carry',
  'counter_tse_transactions': 'what the TSE signed for each German sale (#4369): fiscal records kept with the receipts that cite them (each frozen receipt carries its TSE block) and leaving in the tax authority\'s own export format (DSFinV-K, #4370), never in a workbook',
  'counter_tse_outages': 'the documented outages of a till\'s TSE (#4369, AEAO zu § 146a Nr. 1.14.1): fiscal records leaving with the tax authority\'s export (DSFinV-K, #4370), never in a workbook',
  'counter_evidence': 'the commissioning evidence of the tills (#4932): references to certificates and registrations bound to this installation\'s tills, sites, app release and TSS, which another space must record again for its own tills',
  'counter_exemptions': 'the owner\'s exemptions from the till commissioning (#4932): a decision about this installation\'s tills, with its basis and expiry, kept as the audit record here, never carried into another space',
  'counter_fiscal_exports': 'the record of each export of the till data in the tax authority\'s format (#4370): who exported which period and the fingerprint of the file, an audit record of this installation kept beside the exports it describes, never in a workbook',
  'counter_tse_reopenings': 'the owner\'s decisions to sell on past the cutoff of a TSE outage (#4932): fiscal records of an outage of this installation, kept beside the outage they reopen, never in a workbook',
  'counter_cash_reasons': 'the reasons of cash in and out of a till drawer (#4514): the built-in ones come with every business, its own ones are a few names typed again on Master data, and the cash entries and counts exported keep the code they were recorded with',
  'till_categories': 'the categories a till groups its keys under (#4530): a few names the business types again on Master data, and the items and groups exported keep no till category of their own (their till_category is a parameter, set again from the groups\' sheet by a configuration transfer)',
  'till_layouts': 'the arrangement of a till\'s keys and tools (#4448): it names this installation\'s tills and items by their ids, which a workbook of one business does not carry; a layout is set up again from its trade template in a few taps, and the tills and items it arranges are exported',
  'billing_access_grants': 'an account\'s access to one billing customer\'s documents (#4164): a login of this installation and a one-time code, which identify nobody outside it and must never leave it in a workbook; the billing customers themselves are exported (billing_parties), and access is granted again only by a new invitation',
  'configuration_choice_events': 'the server\'s record of what each confirmation of a business kind did (#4168): append-only provenance of a configuration choice, never a business record; the settings and features it concerns are exported with the workspace, and the person who confirmed is a user id returned to them by their own rights request',
  'plans': 'retired (#4042): a business\'s tariffs are its fee bands; no screen writes a plan and the table waits to be dropped',
  'member_term_changes': 'a member\'s dated plan changes and pauses (#3858): the history of their terms, personal data returned by export_my_data to the member it belongs to; the workbook carries each member\'s current share and status',
  'member_period_terms': 'the terms each subscription invoice was computed with (#3858): derived from the invoices and the members\' plans, personal data returned by export_my_data to the member it belongs to; the workbook carries the invoices',
  'provenance_envelopes': 'server-written evidence of how each durable result of this installation was produced (#3336): insert-only, derived from the results themselves and their producers, not portable configuration',
  'capability_states': 'the operator\'s decision to admit or stop new work of a capability on this installation (#3336): an operational state of this installation, not portable configuration — a space decides again from its feature choice',
  'invoice_originals': 'the record of each issued invoice\'s stored original (#3853): its PDF is a file in the invoice-originals bucket, which a workbook cell cannot hold; the year archive carries each one as that invoice\'s file, and the invoices themselves are exported',
  'organisations': 'a customer\'s businesses grouped under one head (#4004): a link between businesses of this installation, never one business\'s own data; an export is of one business, and its owners set the organisation up again',
  'organisation_houses': 'the birth record of a house created from the head of its organisation (#4005): it names another business of this installation (the head) and the accounts added from it, links an export of one business does not carry; what was carried is in this business\'s own exported configuration, and its prices still to be named are its inactive priced rows',
  'invoice_transmission_artifacts': 'service-only copy of the exact e-invoice bytes prepared for a provider (#3335): a delivery fact of this installation, never client-readable, not portable configuration',
  'badge_auth_attempts': 'service-only attack signals, including token hashes and unknown tags; never disclose credential probes in a workspace workbook (#3091)',
  'workspace_favorites': 'a person\'s own favourite workspaces (#2185): personal data returned by export_my_data to the person it belongs to, not a workspace\'s portable configuration',
  'workspace_ratings': 'a person\'s own 0-5 star ratings of workspaces (#2185): personal data returned by export_my_data to the person it belongs to, not a workspace\'s portable configuration',
  'resource_favorites': 'a member\'s own marks on places (#2185): personal data, returned by export_my_data to the member it belongs to; the places they point at are exported',
  'resource_ratings': 'a member\'s own 0-5 star ratings of places (#2185): personal data, returned by export_my_data to the member it belongs to, not portable configuration',
  'analytics_history': 'when this installation began recording analytics history (#1920); a fact about this installation, not portable configuration — an imported space starts its own history',
  'seat_history': 'analytics evidence written by triggers on this installation (#1920); the seats it describes are exported, and an import records history from the rows it creates',
  'opening_hours_history': 'analytics evidence written by triggers on this installation (#1920); the booking rules it describes are exported',
  'reservation_origins': 'which assistant created a booking, audit evidence of this installation\'s MCP channel (#2145); the reservations it describes are exported',
  'reservation_target_history': 'analytics evidence written by triggers on this installation (#1920); the reservations it describes are exported',
  'retention_holds': 'a legal hold guards this installation\'s own records (#2571): the records it keeps are exported, and the hold itself, its reason and its release, is read in the accounting settings of the space that placed it',
  'retired_invite_codes': 'withdrawn invitation secrets of this installation, kept only to answer "revoked"; never portable configuration (#1652)',
  'workspace_licences': 'the platform\'s licence record (non-profit verification, negotiated plan, billing reference) is not the space\'s data to export or import (0367)',
  'workspace_public_pages': 'publication consent is installation-specific; importing a workspace must not publish it (#1791)',
  'public_workspace_cards': 'derived public projection regenerated only by explicit publication on this installation (#1791)',
  'account_field_audience_spaces': 'a person\'s own choice of which of their spaces sees a field of their account (#1823); it belongs to the account, not to the space, and travels in that person\'s own export',
  'space_inquiries': 'correspondence between a space\'s hosts and a person OUTSIDE it (#1824), readable only by that person and the hosts; an operator\'s export must not carry a stranger\'s messages, and the requester\'s own export does',
  'workspace_applications': 'account-bound request ownership is not portable workspace configuration (#1791)',
  'workspace_application_messages': 'private applicant/reviewer correspondence belongs in subject-access export, not a bulk workspace workbook (#1791)',
  // #1610/#1612 — MCP exposure and consent are authority, not data: an
  // export that carried them would re-activate a workspace's MCP exposure
  // or a person's consent wherever it was imported.
  'workspace_mcp_policies': 'MCP exposure is authority; an import must not re-enable it (#1610)',
  'workspace_mcp_policy_revisions': 'the history of that authority, same reason (#1610)',
  'mcp_connection_scopes': 'a person\'s consent to an assistant, never portable (#1612)',
  'mcp_idempotency': 'replay records of MCP calls, operational state only (#1612)',
  'mcp_action_confirmations': 'a person\'s pending confirmation of an assistant request, never portable (#1619)',
  'mcp_usage': 'the audit of MCP calls and the count the limits read, operational state only (#1630)',
  'bi_views': 'saved Web-BI views (#1923 C) are questions a reader asked of this installation\'s analytics, kept under its rights; a private one travels in its author\'s access export, and none is portable configuration',
  'bi_export_evidence': 'the record that an analytics export was taken (#2581): a digest of figures of this server, never the figures; a copy would claim exports the copy never made',
  'workspace_recovery_evidence': 'the record that an export was taken; a copy of it would claim a backup the copy never had (#1636)',
  'readiness_acknowledgements': 'a person\'s own "later" on a setup section, per installation; a copy must re-ask (#1636)',
  'sample_data_batches': 'which sample data this test space generated (#2872); it names rows of this server, and the sample rows themselves are exported like any other until they are cleared',
  'sample_data_records': 'the ids of one sample batch\'s rows (#2872), so clearing removes exactly them; they name rows of this server',
  'setup_step_drafts': 'a setup step\'s unfinished answers (#2869), never configuration; the copy re-asks, and what was applied is exported where it lives',
  'setup_step_timings': 'how long setup sessions took on this server (#2915), kept without a person and read only as an aggregate over the whole instance; it describes this server\'s guide, not the workspace, and a copy would skew another instance\'s ranges',
  'workspace_setup_journeys': 'the owner\'s answers to the setup questions and the levels they applied (#2868), never configuration; the features the levels wrote are exported where they live, and the copy re-asks',
  // --- the workspace's own questions (#1288) ------------------------
  'workspace_field_labels': 'the question in each language; the definition '
      'itself is exported whole (0540)',
  'workspace_field_options': 'the choices of a choice question; as above',
  'workspace_field_option_labels': 'the choices in each language; as above',
  'privacy_notices':
      'the published privacy notices (#1914); public text every member '
          'reads in the app, and the installation\'s own rows belong to no '
          'space at all',
  'reminder_intents':
      'one row per payment reminder and its delivery status (#1922); the '
          'invoices tab already shows reminders, and this is collection '
          'evidence, not data an operator re-imports',
  'invoice_match_history':
      '#3838 -- how each payment match stood over time: the audit record the '
          'statement reads to tell a past day as it stood; the matches '
          'themselves and the invoices are exported, and a copy would claim '
          'decisions this server never saw',
  'invoice_issue_notices':
      '#3672 -- whether telling a customer about a new invoice was queued: a delivery '
          'record of this server; the invoices and their feed events are exported themselves',
  'till_terminal_codes':
      '#4454 -- the codes that connect a till board, each kept as its hash and valid '
          'minutes: a security record of this server; an export never carries a code or its hash',
  'till_terminal_leases':
      '#4454 -- who sells on a till board: the hash of the board\'s lease token and the cashier\'s '
          'access token, encrypted, erased when the lease ends: a security record of this server; an '
          'export never carries a token or its hash',
  'till_terminals':
      '#4454 -- the till boards connected to the business, with the hash of each '
          'board\'s secret: a security record of this server, bound to the board; an '
          'export never carries a secret or its hash',
  'kiosk_devices':
      '#3675 -- the devices a business enrolled as kiosks, with the hash of each '
          'credential: a security record of this server, bound to the device it '
          'was enrolled on; an export never carries a credential or its hash',
  'invoice_email_sends':
      '#3673 -- the e-mail sends of invoices, each with its provider answer: '
          'delivery evidence of this server, kept beside the reminder e-mails and '
          'like them outside the export; the invoices are exported themselves',
  'reminder_email_sends':
      '#3673 -- the e-mail sends of payment reminders, each with its provider '
          'answer: delivery evidence of this server, kept beside the reminder '
          'evidence and like it outside the export; the invoices are exported themselves',
  'reminder_attempts':
      'the append-only delivery evidence of each reminder (#1922); as above',
  'workspace_field_value_options':
      'which choices one member made; personal in the same way',
  'workspace_field_retention_holds':
      'a documented legal basis for keeping one question\'s answers after '
          'erasure (#1912); it governs personal data, so it stays with the '
          'owner and the privacy policy rather than in a spreadsheet',

  // --- secrets: exporting them would hand over a credential ---------
  'payment_credentials':
      'a payment provider secret. An export is copied, mailed and left '
          'in a downloads folder; a credential must not travel that way',
  'einvoice_credentials':
      'as above — the platform credential that lets the workspace '
          'transmit invoices in its own name',

  // --- audit logs: the operator's own record, not their data --------
  'data_access_log':
      'who looked at what, written by the server. It is evidence about '
          'the operator, and an export they control must not be its only '
          'copy',
  'platform_access_log':
      "the platform owner's audit of their own access — not the "
          "workspace's data at all",

  // --- derived: recomputed from what IS exported --------------------
  'invoice_match_payments':
      'the junction under invoice_matches, which is exported whole (0540)',

  // --- configuration: the configuration export owns these -----------
  'workspace_documents': 'configuration: the document library',

  // --- operational state, not a record of the space -----------------
  'realtime_deletions':
      'a ten-minute signal that rows were deleted, kept only so live '
          'clients of the workspace refresh (#3101); not a record',
  'deployments':
      'a dev/prod transfer log belonging to the environment pair, not '
          'to either workspace',
  'invitations':
      'pending invitations are transient, and each names a person who '
          'is not yet a member',
  'member_badges':
      'a badge identifier is an access credential; #662 governs it',
  'member_notes':
      "notes written ABOUT a member by an administrator — the member's "
          'own copy is the subject-access export, not this one',
  'conversations':
      'messages between members. The operator is not a party to them, '
          'and a bulk export would hand over private correspondence',
  'managed_identities':
      'a profile the workspace holds until its person claims it; the '
          'member rows are exported',
  'workspace_creation_requests':
      '#1303 — the claim a creation request made, keyed by the creator; it '
          'belongs to the act of creating, and the workspace it made is the '
          'export itself',
  'workspace_template_applications':
      '#1276 — when a template was applied and what the workspace held '
          'before; the configuration it changed is exported itself',
  'reservation_requests':
      'a request that became a reservation or was refused — the '
          'reservations themselves are exported',
  'purchase_settlement_allocations':
      '#2574 — the append-only link from a claim to a payment; it names rows '
          'of this server',
  'purchase_sources':
      '#2573 — the links from a purchase to the expenses and invoices that '
          'evidence it; they name rows of this server',
  'standalone_invoice_drafts':
      '#4165 — an unissued working draft of a standalone invoice: not a '
          'record until it is issued, and the issued invoice is exported',
  'financial_command_receipts':
      '#2585 — the receipt of a native financial command attempt (request id and '
          'the invoice or event it made); technical recovery state, never a '
          'workbook row',
  'bank_accounts':
      '#4496 — the bank accounts a business reads its statements into: the bank keeps the account '
          'and its movements; the payments the movements became are exported as ledger rows',
  'bank_statements':
      '#2380 — a bank file read into the space: what the bank itself issued and keeps; '
          'the payments its movements became are exported as ledger rows',
  'bank_statement_lines':
      '#2380 — the movements of a bank file read into the space, and their links to the '
          'payments, invoices and outgoing payments of this server, which are '
          'exported themselves',
  'verifactu_records':
      '#2358 — the Verifactu alta and anulación records of a Spanish seller, chained '
          'by their huella: they are produced to the AEAT from this server; the '
          'invoices they record are exported themselves',
  'provider_settlement_costs':
      '#3504 -- the costs a payment provider kept in a settlement, as it reported them: '
          'the provider issues and keeps them; the payout they belong to is a provider_payouts row',
  'payment_reconciliation_checks':
      '#4126 -- when the reconciliation last asked about an open attempt and how often: '
          'operating state of a job, nothing a business owns or exports',
  'payment_reconciliation_runs':
      '#4126 -- what each reconciliation run did with the attempts left open with a payment '
          'provider (counts, and attempt ids with a reason word): an operational record of a '
          'job, kept for its retention; the payments themselves are exported',
  'payment_reconciliation_state':
      '#4126 -- the reconciliation schedule\'s lease per business: operating state of a job, '
          'nothing a business owns or exports',
  'einvoice_receive_states':
      'how receiving suppliers\' invoices stands (the switch, how far the platform was read, the lease, the '
          'failures and the next attempt): operating state of a job; the documents it received are exported',
  'provider_settlement_polls':
      '#3510 -- the settlement schedule\'s own state (where a read continues, its lease, '
          'failures and next attempt): operating state of a job, nothing a business owns or exports',
  'provider_settlement_reviews':
      '#3510 -- settlement reports of a payment provider that the recorder refused and '
          'kept for review: the provider issues and keeps the reports; nothing of them is booked here',
  'national_channel_acceptances':
      '#3159 — the receipt of a national e-invoicing channel (SdI, Verifactu) that '
          'accepted a submission of the space: the channel issues and keeps it; it '
          'says a test passed, and marks who issued before the operator recorded evidence',
  'national_channel_authorisations':
      'the production authorisations the operator of this server recorded: an issuer, a digest of '
          'its connection here and a reference; they hold for this server\'s connection only',
  'provider_payouts':
      '#2380 — the payouts a payment provider reported: the provider issues and keeps '
          'them; the payments they carried are exported as ledger rows',
  'bank_line_unlinks':
      'BK1 of #5136 — the record of such a movement detached: it names a bank '
          'line, its link record and a member of this server',
  'bank_line_unmatches':
      '#2380 — the record of a match of money in undone: it names a bank line, '
          'an invoice, a payment credit and two events of this server, which are '
          'exported or kept themselves',
  'ledger_charge_moves':
      'the record of a charge put onto the next bill: it names three ledger entries, their person and who did it, and the '
          'entries themselves are exported',
  'ledger_credit_moves':
      '#2380 — the record of a payment credit moved to another member: it names '
          'two ledger entries, a reversal and two members of this server, which '
          'are exported themselves',
  'bank_line_closures':
      '#5136 — the record of a bank movement set aside or marked as a '
          'provider\'s payout arriving: it names a bank line, a payout and a '
          'member of this server, which are exported themselves',
  'bank_line_customer_payments':
      '#5136 — the record of money in taken as a customer\'s payment: it names '
          'a bank line, a ledger entry and two members of this server, which are '
          'exported themselves',
  'bank_line_links':
      'BK1 of #5136 — the record of a bank movement attached to a declared '
          'payment or to a refund: it names a bank line, a ledger entry or an '
          'invoice, and a member of this server, which are exported themselves',
  'bank_line_pairs':
      '#5285 — the record of two bank movements paired as a transfer between '
          'own accounts: it names two bank lines and a member of this server, '
          'which are exported themselves',
  'bank_line_payment_reversals':
      '#5136 — the record of such a payment taken back: it names a bank line, '
          'two ledger entries and two members of this server, which are '
          'exported themselves',
  'bank_line_payments':
      '#5202 — the further payments out one bank movement carries: it names a '
          'bank line, a payment made and a member of this server, which are '
          'exported themselves',
  'bank_line_receipts':
      'the further payments of customers one bank movement carries: it names a '
          'bank line, a ledger entry and two members of this server, which are '
          'exported themselves',
  'bank_line_reopenings':
      '#5136 — the record of such a movement reopened: it names a bank line, '
          'its closing record and a member of this server',
  'bank_line_unreconciliations':
      '#2380 — the record of a reconciliation of money out undone: it names a '
          'bank line and an outgoing payment of this server, which are exported '
          'or kept themselves',
  'document_exchange_rates':
      '#3031 — the rate recorded with a purchase in another currency; it names '
          'purchase documents of this server, and the posted exports carry it '
          'beside each converted line',
  'purchase_order_counters':
      '#3307 — the last number each year of the purchase order series; its '
          'state, not a record, and the orders carry their numbers',
  'purchase_order_mail_settings':
      '#3307 — the sender of the order mail and whether a key is stored; '
          'configuration set again in the settings, the key itself stays in '
          'the secret store',
  'purchase_requests':
      '#2573 — replay ledger of the purchase writes (request ids and their '
          'committed answers); technical, never a workbook row',
  'purchase_commitment_matches':
      '#2575 — the append-only link from a lease\'s expected rent to the bill '
          'lines that replaced it; it names rows of this server',
  'room_rental_audience':
      '#2568 — who may book a rented room; it names members and plans of this '
          'server',
  'reservation_charges':
      '#2575 — the quote behind a ledger charge for a rented room; it names '
          'reservations and ledger rows of this server',
  'bi_cost_allocation_rules':
      '#2582 — how this server\'s space spreads its shared costs over its '
          'resources, by revision; a fresh space imports no rule it did not '
          'write',
  'book_exports':
      '#2365 — the log of the files this server handed out, with their '
          'sha256; it describes exports of this server only',
  'accounting_connections':
      '#2370 — an issuer\'s link to an accounting system. It holds no token '
          '(those are in Vault and no table readable by a member carries '
          'one), but it is authority: a copy must not claim a connection '
          'the copy never signed in to',
  'accounting_maps':
      '#2370 — what each key of these books is called in one connected '
          'system; it belongs to that connection, and a copy holds no '
          'connection to read it',
  'accounting_deliveries':
      '#2370 — what was handed to an accounting system, per document, '
          'with its digest; evidence of this server\'s transfers, which a '
          'copy never made',
  'hmrc_submissions':
      '#2470 — the in-flight claim and the kept receipt of a submission to '
          'HMRC; evidence of this server\'s own filing, which a copy never made',
  'supplier_bank_revisions':
      '#2567 — sensitive payee bank details and their change history; '
          'never part of a workbook that is shared on',
  'supplier_review_candidates':
      '#2567 — a transient to-do (which invoice waits for a supplier '
          'decision), derived from the source documents',
  'vat_return_entries':
      '#2357 — what a filed VAT return declared, per document; it belongs '
          'to the filing on this server and is recomputed from nothing a '
          'fresh space could import',
};


/// #4396 (1047) -- the tables the export writes whole are rows of `public.export_tables`, written by migrations between
/// these markers: a table added is an inserted row, a table removed a deleted one.
const _exportRowsBegin = '-- BEGIN EXPORT TABLE ROWS';
const _exportRowsEnd = '-- END EXPORT TABLE ROWS';
final _exportRow = RegExp(r"^\('([a-z_][a-z0-9_]*)', (?:null|'[A-Za-z]+')\)[,;]?$", multiLine: true);
final _exportDelete = RegExp(r"^delete from public\.export_tables where table_name = '([a-z_][a-z0-9_]*)';$", multiLine: true);

/// The tables the marked blocks of the migration [sources] (in migration order) accumulate.
Set<String> exportTableRows(Iterable<String> sources) {
  final tables = <String>{};
  for (final source in sources) {
    var from = 0;
    while (true) {
      final begin = source.indexOf(_exportRowsBegin, from);
      if (begin < 0) break;
      final end = source.indexOf(_exportRowsEnd, begin);
      if (end < 0) throw const FormatException('an export table block is not closed');
      final block = source.substring(begin, end);
      final steps = <int, void Function()>{
        for (final m in _exportRow.allMatches(block)) m.start: () => tables.add(m.group(1)!),
        for (final m in _exportDelete.allMatches(block)) m.start: () => tables.remove(m.group(1)),
      };
      for (final at in steps.keys.toList()..sort()) {
        steps[at]!();
      }
      from = end;
    }
  }
  return tables;
}

void main() {
  test('every workspace-scoped table is exported or exempt with a reason '
      '(#1310 S2)', () {
    final scoped = _workspaceScopedTables();
    expect(
      scoped,
      isNotEmpty,
      reason: 'the migration scan found no workspace_id tables at all — '
          'the regexes stopped matching, which would make this whole '
          'test vacuous',
    );

    final decided = {..._exported, ..._notExported.keys};
    final undecided = scoped.difference(decided).toList()..sort();

    expect(
      undecided,
      isEmpty,
      reason: 'these tables carry a workspace_id and the workspace '
          'export neither includes them nor says why not:\n'
          '${undecided.join('\n')}\n\n'
          'Add each to _exported (and to the workbook) or to '
          '_notExported with the reason it is right to leave out. An '
          "operator's export of their own space may be partial, but not "
          'by accident (#1310).',
    );
  });

  test('every exemption names a table that exists', () {
    // A reason for a table nobody has any more is a comment pretending
    // to be a decision — and it hides the real question when the table
    // comes back under another name.
    final scoped = _workspaceScopedTables();
    final stale = _notExported.keys
        .where((t) => !scoped.contains(t))
        .toList()
      ..sort();
    expect(
      stale,
      isEmpty,
      reason: 'these exemptions name tables that no longer carry a '
          'workspace_id (renamed, dropped, or never existed):\n'
          '${stale.join('\n')}',
    );
  });

  test('nothing is both exported and exempt', () {
    final both = _exported.intersection(_notExported.keys.toSet()).toList()
      ..sort();
    expect(both, isEmpty,
        reason: 'a table cannot be both in the export and exempt from '
            'it — one of the two lists is wrong:\n${both.join('\n')}');
  });

  // #2859 — the table list above says which tables are decided. These
  // measure what the decisions leave open, in a baseline that may only
  // fall: the columns of an exported table that reach no sheet, the
  // sources that write only some of their rows, the tables with no
  // workspace_id that hang off a workspace table and were never decided,
  // and the exemptions that argue about importing into a fresh space —
  // which says nothing about the operator's copy of their own data.
  test('what the export leaves open only shrinks (#2859)', () {
    final actual = _openItems();
    final file = File(_baselinePath);
    if (Platform.environment['UPDATE_EXPORT_COVERAGE'] == '1') {
      file.writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert(actual)}\n');
    }
    final baseline = (jsonDecode(file.readAsStringSync()) as Map)
        .map((k, v) => MapEntry(k as String,
            (v as List).map((e) => e as String).toSet()));
    final added = <String>[];
    final gone = <String>[];
    for (final key in {...actual.keys, ...baseline.keys}) {
      final now = actual[key]?.toSet() ?? const <String>{};
      final then = baseline[key] ?? const <String>{};
      added.addAll(now.difference(then).map((e) => '$key: $e'));
      gone.addAll(then.difference(now).map((e) => '$key: $e'));
    }
    expect(added, isEmpty,
        reason: 'new open items — export them (declare them in '
            'workspace_export_sources.dart) or give a reason:\n'
            '${added.join('\n')}');
    expect(gone, isEmpty,
        reason: 'these are decided now — lower $_baselinePath by running '
            'this test with UPDATE_EXPORT_COVERAGE=1:\n${gone.join('\n')}');
  });

  test('the tables written whole are the ones the server answers (#2860)',
      () {
    final declared = {
      for (final s in workspaceExportSources)
        if (s.everyColumn) s.table,
    };
    expect(declared, exportTableRows([
      for (final f in sqlFiles('supabase/migrations')) f.readAsStringSync(),
    ]),
        reason: 'a table written whole is a row of public.export_tables (#4396, 1047): append '
            "('<table>', null) between the export table markers in the migration that adds it");
  });

  test('no migration after 1047 lists the export tables in the function (#4396)', () {
    final listed = [
      for (final f in sqlFiles('supabase/migrations'))
        if (f.uri.pathSegments.last.compareTo('1047') > 0 &&
            f.readAsStringSync().contains(RegExp(r'v_tables\s+text\[\]')))
          f.uri.pathSegments.last,
    ];
    expect(listed, isEmpty, reason: 'append the table to export_tables instead');
  });

  test('the rows are read in order, the latest block winning, a deleted table gone (#4396)', () {
    const blocks = [
      "$_exportRowsBegin\ninsert into public.export_tables (table_name, required_permission) values\n('a', null),\n('b', 'viewFinances');\n$_exportRowsEnd",
      "$_exportRowsBegin\ninsert into public.export_tables (table_name, required_permission) values\n('c', null);\n"
          "delete from public.export_tables where table_name = 'a';\n$_exportRowsEnd",
    ];
    expect(exportTableRows(blocks), {'b', 'c'});
    expect(exportTableRows(['no block here']), isEmpty);
  });

  test('a declared column the sheet does not write is found (#3989)', () {
    final written = _writtenNames();
    // The real sources: every column is written but the ones the baseline
    // names (and the invoice's three are written now).
    final invoices = declaredNotWritten(
      workspaceExportSources.where((s) => s.table == 'invoices'),
      written,
    );
    expect(invoices, isEmpty);
    // Planted: a source declares a column its sheet has no header for, and a
    // source points a column at a header the sheet does not have.
    const planted = [
      ExportSource(
        'invoices',
        sheets: ['Invoices'],
        columns: {'number', 'ghost_column', 'total_cents', 'lost'},
        headers: {'total_cents': 'total', 'lost': 'not_a_header'},
      ),
    ];
    expect(declaredNotWritten(planted, written), [
      'invoices.ghost_column',
      'invoices.lost',
    ]);
    // A header the sheet lost is found too: the same source over a workbook
    // whose Invoices sheet no longer has `total`.
    final without = {
      ...written,
      'Invoices': written['Invoices']!.difference({'total'}),
    };
    expect(declaredNotWritten(planted, without), contains('invoices.total_cents'));
    // An alias of a column the source does not declare is stale.
    for (final s in workspaceExportSources) {
      expect(s.columns.containsAll(s.headers.keys), isTrue,
          reason: '${s.table} renames a column it does not declare');
    }
  });

  // A customer met once is a customer: a mark on its member row and the same billing party, no table of its own, so
  // the export and the erasure that carry every customer carry it too.
  test('a one-time customer is exported as any customer', () {
    final sql = File('supabase/migrations/1253_one_time_customer.sql').readAsStringSync().toLowerCase();
    expect(RegExp(r'\bcreate table\b').hasMatch(sql), isFalse, reason: 'a one-time customer has no table of its own');
    expect(sql, contains('alter table public.members add column if not exists one_time boolean'));
    final tables = {for (final s in workspaceExportSources) s.table};
    expect(tables, containsAll(['members', 'billing_parties']));
    expect(replaySchema()['members']!.columns, contains('one_time'));
  });

  test('a received invoice is exported with the way it came and its lines', () {
    final source = workspaceExportSources.singleWhere((s) => s.table == 'einvoice_inbox');
    expect(source.everyColumn, isTrue);
    expect(replaySchema()['einvoice_inbox']!.columns, containsAll(['origin', 'lines']));
    expect(_notExportedColumns['einvoice_inbox'], isNot(anyOf(contains('origin'), contains('lines'))));
  });

  test('the column replay sees what the export needs (#2859)', () {
    final schema = replaySchema();
    for (final source in workspaceExportSources) {
      final table = schema[source.table];
      expect(table, isNotNull, reason: '${source.table} is not a table');
      final unknown = source.columns.difference(table!.columns);
      expect(unknown, isEmpty,
          reason: '${source.table} declares columns it does not have');
    }
    expect(schema['seats']!.columns, contains('parking_kind'));
    expect(schema['event_decisions']!.references, contains('events'));
  });
}

const _baselinePath = 'docs/design/EXPORT_COVERAGE_BASELINE.json';

/// An exemption whose reason is about importing into another space: right
/// for the configuration transfer, no argument against the operator's own
/// copy. A reason that is truly transfer-only says `[transfer-only]`.
final _importArgument =
    RegExp(r'\bimport|fresh space', caseSensitive: false);

Map<String, List<String>> _openItems() {
  final schema = replaySchema();
  final scoped = _workspaceScopedTables();
  final decided = {..._exported, ..._notExported.keys};
  List<String> sorted(Iterable<String> it) => it.toList()..sort();
  return {
    for (final source in workspaceExportSources)
      if (schema[source.table] case final table?)
        'columns.${source.table}': sorted(table.columns
            .difference(source.everyColumn ? table.columns : source.columns)
            .difference(systemColumns)
            // The export is of one workspace: its id is the whole file's.
            .difference(const {'workspace_id'})
            .difference(_notExportedColumns[source.table] ?? const {})),
    // #3989 — columns a source declares that its sheets do not write.
    'declaredNotWritten': declaredNotWritten(
      workspaceExportSources,
      _writtenNames(),
    ),
    'partialSources': sorted([
      for (final s in workspaceExportSources)
        if (s.partial != null) s.table,
    ]),
    'undecidedChildTables': sorted([
      for (final t in schema.values)
        if (!t.columns.contains('workspace_id') &&
            !decided.contains(t.name) &&
            t.references.any(scoped.contains))
          t.name,
    ]),
    'importArguedExemptions': sorted([
      for (final MapEntry(:key, :value) in _notExported.entries)
        if (_importArgument.hasMatch(value) &&
            !value.startsWith('[transfer-only]'))
          key,
    ]),
  };
}

/// What the workbook's writers put on each sheet, read from the writers
/// themselves (never from a list kept beside them): the header row of every
/// sheet they build over empty inputs, and, for a sheet of `field` / `value`
/// rows (the Overview), the fields it writes.
Map<String, Set<String>> _writtenNames() {
  final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.single;
  final sheets = [
    ...buildWorkspaceExcelExport(
      workspace: workspace,
      enabledFeatures: const {},
      levels: const [],
      plansByLevel: const {},
      people: (members: const [], profilesByUserId: const {}, paymentTermProfiles: const {}),
      bookings: (rows: const [], rentInvoices: const {}),
      ledger: const [],
      pendingEvents: const [],
      paymentIntents: const [],
      services: const [],
      invoices: const [],
      transmissionsByInvoice: const {},
    ),
    ...buildWorkspaceExcelDetailSheets(
      WorkspaceExportDetails(
        workspace: workspace,
        levels: const [],
        plansByLevel: const {},
        memberName: const {},
        ledger: const [],
        events: const [],
        decisions: const {},
        invoices: const [],
      ),
    ),
  ];
  return {
    for (final sheet in sheets)
      sheet.name: {
        for (final h in sheet.rows.first) '$h',
        if (sheet.rows.first.join(',') == 'field,value')
          for (final row in sheet.rows.skip(1)) '${row.first}',
      },
  };
}

/// `table.column` of every column [sources] declare that none of their sheets
/// write under the column's own name or the one the source gives it
/// (`headers`), sorted.
List<String> declaredNotWritten(
  Iterable<ExportSource> sources,
  Map<String, Set<String>> written,
) =>
    [
      for (final source in sources)
        if (!source.everyColumn)
          for (final column in source.columns)
            if (!{
              for (final sheet in source.sheets) ...?written[sheet],
            }.contains(source.headers[column] ?? column))
              '${source.table}.$column',
    ]..sort();

/// Columns of an exported table left out on purpose, and why.
const Map<String, Set<String>> _notExportedColumns = {
  'members': {
    // the group a billing customer is sorted into: this installation's own row, named by its id; the groups themselves
    // are exported whole
    'customer_group_id',
    // which record this one was joined into: the joinings are exported whole, with both records
    'joined_into',
  },
  'services': {
    // Who changed which value last and when, as account ids of this installation: a stamp like the row's own system
    // columns, which another installation makes for itself.
    'value_changes',
    // #4293 — the place an item belongs at: this installation's own place row. The places of a
    // configuration transfer are made again on import, so the id means nothing there; the home
    // is advice that moves no stock, set again from the registry.
    'home_location_id',
    // #4361 — the group an item belongs to and the parameters it keeps of its own
    // (tag mode, count cycle, weight, age, label, till category and colour, deposit).
    // The group is this installation's own row and the parameters are read through it
    // (item_effective_core); a configuration transfer carries the groups' own sheet and
    // sets the items' parameters again from it, as it sets the home above.
    'group_id', 'group_overrides', 'tag_mode', 'count_every_days',
    'sold_by_weight', 'weight_basis', 'min_age', 'label_template',
    'till_category', 'quick_key_colour', 'deposit_item_id', 'deposit_minor',
    // #4520 — whether the item's till key shows its stock: a parameter like the till category above.
    'till_shows_stock',
    // #4479 — the units an item keeps of its own against its group (purchase and sale unit, factors, sale price):
    // overrides of the group's values, read through item_effective_core like the parameters above and set again
    // from the group's sheet by a configuration transfer.
    'default_purchase_unit', 'default_purchase_factor_num', 'default_purchase_factor_den',
    'default_sale_unit', 'default_sale_factor_num', 'default_sale_factor_den', 'default_sale_price_cents',
    // #4479 — the purchase VAT and the receive unit an item keeps of its own against its group: overrides like the units above, read
    // through item_effective_core and set again from the group's sheet by a configuration transfer.
    'default_purchase_vat_rate_id', 'default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den',
    // #4529 — the record of the category a service is listed under: the sheet carries its text (`category`, the label); the table
    // service_categories joins the business's export, and the identity is this installation's own, set again from the label.
    'category_id',
    // #4523 — the text a label format held before the upgrade cleared it: a mark for this installation's owner to choose
    // a format again, read through the label read; a configuration transfer carries the format itself.
    'label_template_lost',
  },
  'reservations': {
    // #4216 — whether a removed place was a hidden one: the reading rule of a
    // booking that names no place any more, decided by this installation's
    // plan; the booking's own facts, its label included, are its own record.
    'removed_place_hidden',
    // #4690 — whether a booking is a place rented out: the booking is exported with its member (the
    // customer) and its frozen charge, which say it was a rental; the marker follows when the
    // workspace export is next restated.
    'rented',
    // #4720 — the unit a rental's length was chosen in: its frozen charge (exported) names the unit and count it was
    // priced by; the marker follows when the workspace export is next restated.
    'rental_unit',
  },
  'invoices': {
    // #3853 — whether this installation keeps the invoice's stored original:
    // a fact of this installation's store, which the original's own record
    // states; the invoice's own facts are exported.
    'keeps_original',
    // where the goods of a credit note go: the stock movements of its return, exported whole, say where they went
    'credit_goods',
    // #4165 — the invoice source and its service and due dates: read by the
    // invoice reader and the workbook with the standalone composer (A2); the
    // lines, totals and parties of the invoice are exported.
    'source',
    'service_date',
    'due_on',
  },
  'invoice_transmissions': {
    // #3335 — the dispatch bookkeeping of an e-invoice submission (its
    // business key, binding, owner, generation, deadline,
    // phase, document verdict, last query error and manual resolution):
    // delivery state of this installation towards one provider, not
    // portable configuration; the sent facts (status, receipt) stay exported.
    'phase',
    'business_key',
    'binding_hash',
    'owner_id',
    'generation',
    'deadline',
    'verdict',
    'query_error',
    'requested_by',
    'resolved_by',
    'resolved_reason',
    'resolved_evidence',
    'resolved_at',
    // #3883 — a sandbox test document is no invoice's: the export writes
    // each invoice's sending time and leaves the tests out.
    'kind',
  },
  'payment_intents': {
    // #2380 — the provider's settlement facts of a payment (its fee, net,
    // their currency, its transaction and payout): what the provider
    // reports and keeps; the export carries the payment itself.
    'provider_fee_cents',
    'provider_net_cents',
    'provider_fee_currency',
    'provider_transaction_id',
    'payout_id',
    // #3925 — when a person looked at a reversal: the decision surface's
    // working state, not a fact of the payment (its reversal is exported).
    'reversal_reviewed_at',
    // #3556 — the invoices a payment still being processed names, and when
    // its member withdrew them: working state until the money arrives; what
    // a settled payment paid is its invoice matches, which are exported.
    'claimed_invoice_ids',
    'claim_withdrawn_at',
    // ... and what its settlement applied and left out: the applied parts
    // are the exported matches; the rest stayed the payer's credit.
    'claim_outcome',
    // ... and when the payment flow handed the intent to its provider: when
    // its claim may lapse, a fact of this installation's payment flow.
    'handed_at',
  },
  'einvoice_inbox': {
    // The received document itself: it travels as a file of its own, not
    // as one cell of a sheet: e-invoices-received/einvoice_inbox-<id>.xml in
    // the export's ZIP.
    'source_xml',
  },
  'einvoice_deliveries': {
    // The original as received: a file, not one cell of a sheet, as above:
    // e-invoices-received/einvoice_deliveries-<id>.xml, .pdf or .bin.
    'source_bytes',
  },
  'ledger_entries': {
    // A description as frozen facts (#3809): what a document prints in its
    // own language. The export carries the description itself, the fallback
    // text that says the same.
    'text_facts',
  },
  'profiles': {
    // The hash of a person's badge PIN (#662): a credential, never in a
    // workbook that is shared on.
    'pin_hash',
    // The person's own default workspace, by reference (#2563): a personal
    // preference, exported by export_my_personal_data_v1, never a fact of
    // the workspace; another installation's id must not travel as data.
    'default_workspace_network_id',
    // The day a person's weeks start on (#3648): how their own screens draw
    // a calendar, a display preference like their clock, never a fact of
    // the workspace.
    'week_start',
    // #3649 — the region of the person's address: the workbook carries the
    // address as one composed column, which takes the region when the
    // address is laid out per country (#3649, leaf 1); the person's own
    // export carries it now.
    'subdivision',
  },
  'workspaces': {
    // #3850 — whether the document language 0753 gave the business still
    // waits for an administrator: a to-do of this space, recomputed when the
    // language is saved; the language itself is exported.
    'document_language_confirmed',
    // Since when this business was live for the first time: a copy starts its
    // own life, so it is live from the day it is made live itself.
    'live_since',
    // The birth record `installation id:local id` (#2561): stamped by the
    // host the row was born on and recomputable from it; a workbook that
    // moves between installations must not carry it as data.
    'network_id',
    // #4004 — the organisation this business is a house of on this
    // installation: a link to other businesses, which an export of one does
    // not carry; its owners set the organisation up again.
    'organisation_id',
    // #3703 — when the owner last confirmed the VAT regime on its editor: a
    // to-do of this space like the document language's, stamped by this
    // installation's clock; the regime itself is exported.
    'vat_regime_confirmed_at',
    // The first day that is counted by the time booked on it: kept by the server for the months this business had before it; a copy
    // begins with the rule.
    'whole_day_counts_two_from',
  },
};
