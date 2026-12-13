// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1238 — every table that holds a member's data is either exported or
// exempt on the record.
//
// `export_my_data` returns eight tables. The schema has twenty that
// carry a `member_id` or a `user_id`. Nothing said which of the other
// twelve were a deliberate omission and which were simply forgotten,
// and no test would have noticed a thirteenth arriving.
//
// The subject-access right is not "most of your data", so the list of
// what is left out has to be an argument rather than an accident. Each
// exemption below carries its reason; a new table with a member column
// and no decision fails this test.

import 'package:flutter_test/flutter_test.dart';
import 'lint_sources.dart';

/// The LATEST definition of `export_my_data` across every migration —
/// an anchored patch may redefine it, and reading the first definition
/// would test a function the database no longer has.
///
/// Two idioms add a table to the export, and both count here. A later
/// migration may restate the whole function, and it may instead patch
/// it in place (`pg_get_functiondef` + an anchored replace, the house
/// idiom for a function too long to restate — 0247 adds `custom_roles`
/// that way). Reading only the restatements would report a table as
/// missing that the database has returned for months.
String _latestExportBody() {
  final files = sqlFiles('supabase/migrations');
  var body = '';
  final patches = <String>[];
  for (final f in files) {
    final sql = f.readAsStringSync();
    final at = sql.indexOf(
        'create or replace function public.export_my_data');
    if (at >= 0) {
      final end = sql.indexOf(r'$$;', at);
      body = end < 0 ? sql.substring(at) : sql.substring(at, end);
      patches.clear();
    }
    // An anchored patch: from the read of the current definition to the
    // assertion that the anchor matched is exactly the new text.
    final patch = sql.indexOf("pg_get_functiondef('public.export_my_data");
    if (patch >= 0) {
      final end = sql.indexOf('if v_patched is null', patch);
      patches.add(end < 0 ? sql.substring(patch) : sql.substring(patch, end));
    }
  }
  return body.isEmpty ? '' : '$body\n${patches.join('\n')}';
}

/// Tables with a member or user column that `export_my_data` does not
/// return, and why each is right to leave out.
const Map<String, String> _notExported = {
  // #4735 M3 -- the person's meetings belong to their account, not to a business.
  'me_meeting_guests': 'in export_my_personal_data_v1 (meeting_invitations)',
  // #4735 M2 -- the person's calendar address: the hash of a secret nobody can read back, and what it shows.
  'me_function_preferences': 'which Me functions the person hides: a display choice of their own, shown and changed '
      'in their own profile settings, holding nothing about them',
  'me_calendar_feeds': 'the hash of the address\'s secret and the choice of what it shows; the dates it serves are '
      'the person\'s own, exported from their tables',
  // #3630 (S1) -- a person's bookings, enrolments and notices are exported since 1080 (#3632); a practitioner's
  // member link is written by #3855's link editor, which adds it there.
  'session_practitioners': 'no member link is written yet (#3855 adds it to export_my_data)',
  'till_terminal_leases':
      '#4454 -- a cashier\'s authorization of a till board: the hash of the board\'s lease token and the '
      'cashier\'s sign-in, sealed and erased when it ends; a security record, not the subject\'s data -- '
      'what they sold on the board is in their receipts',
  'service_fulfilments':
      '#4178 — the engagement of a service the business ordered for a billing '
          'customer, keyed by that customer\'s subject. A customer has no account '
          'here, so no export_my_data call is theirs; a rights request is answered '
          'by the space (record_rights_request) from the workspace records export, '
          'which carries the engagement tables (0852)',
  'service_fulfilment_transitions':
      '#4178 — one step of such an engagement, stamped with the issuer who took '
          'it. The issuer\'s own export is the space\'s workspace records export, '
          'which carries the steps (0852); a customer is not an account of this '
          'export',
  'customer_quotes':
      '#4166 — an offer the business made to a billing customer, keyed by '
          'that customer\'s subject. A customer has no account here, so no '
          'export_my_data call is theirs; a rights request is answered by the '
          'space (record_rights_request) from the workspace records export, '
          'which carries the quote tables (0828)',
  'customer_orders':
      '#4623 — an order a billing customer placed with the business, keyed by '
          'that customer\'s subject. A customer has no account here, so no '
          'export_my_data call is theirs; a rights request is answered by the '
          'space (record_rights_request) from the workspace records export, '
          'which carries the order tables (1115)',
  'billing_parties':
      '#4164 A1 — the billed name, address, tax identifiers and contact the '
          'business holds for a customer it invoices. A customer-only subject '
          'has no account, so no export_my_data call is theirs; a rights request '
          'is answered by the space (record_rights_request) from the workspace '
          'records export, which carries this table (0825); the name and '
          'address are already on each invoice the person is billed on',
  'billing_party_links':
      '#4168 — that a billing customer of a business is another business, '
          'keyed by that customer\'s subject. A customer has no account here, '
          'so no export_my_data call is theirs; the asking business exports the '
          'links in its workspace records export, and the business asked exports '
          'its decided links in its own (1048)',
  'guest_passes':
      '#3308 — a pass sold at the desk to a guest, keyed by the guest\'s '
          'customer record. A guest has no account, so no export_my_data call '
          'is theirs; a rights request is answered by the space from the '
          'workspace workbook, which carries the passes, the record\'s '
          'managed identity and its invoices',
  'bi_export_evidence':
      '#2581 — that an analytics export was taken: who, which report and '
          'revision, the format and a digest of the figures, never a figure '
          'or a name. Evidence the workspace keeps about its own figures; the '
          'person\'s link to it is erased with their account',
  'room_rental_audience':
      '#2568 — who may book a rented room: a configuration of the room, '
          'not a record about the member; it changes nothing the member owns',
  'reservation_charges':
      '#2575 — the frozen quote behind a ledger charge for a use of a rented '
          'room (unit, units, fee, VAT); what the member was charged is the '
          'ledger row, exported with the ledger',
  'room_rental_fees':
      '#2568 — what a use of a rented room costs one audience entry: a price '
          'list of the room; what a member is charged is a ledger row, exported '
          'with the ledger',
  'purchase_order_sends':
      '#3307 — an attempt to e-mail an order of the space to its supplier: '
          'who started it is a workspace record, in the workspace export',
  'invoice_email_sends':
      '#3673 — an attempt to e-mail an invoice: who sent it and the address it '
          'went to are delivery evidence of the space; the member\'s invoices are '
          'exported themselves',
  'reminder_email_sends':
      '#3673 — an attempt to e-mail a payment reminder: who sent it and the '
          'address it went to are collection evidence of the space, beside the '
          'reminder evidence; the member\'s invoices and reminders are exported themselves',
  'invoice_match_history':
      '#3838 — how a payment match stood over time, with who acted: an '
          'audit record of the space\'s money; the member\'s invoices and '
          'payments are exported themselves',
  'purchase_order_receipts':
      '#3307 — a delivery of an order of the space, with who recorded it: a '
          'workspace record, in the workspace export',
  'stock_returns':
      '#4172 — a return or a correction of the space\'s goods, with who made '
          'it: a workspace record, in the workspace export',
  'stock_movements':
      '#3824 — goods moved between two places of the space, with who moved '
          'them: a workspace record, in the workspace export',
  'outgoing_payments':
      '#2574 — a payment a person reported as made to a member; its effect '
          'on the member\'s account is a ledger row, exported with the ledger',
  'purchase_settlement_allocations':
      '#2574 — the append-only link from a claim to a payment; it names rows '
          'exported elsewhere (the payment, the ledger entry)',
  'bank_line_unmatches':
      '#2380 — the append-only record of a match of money in undone; it records '
          'who undid it (a member) but is an accounting history of the space, '
          'not the person\'s own data',
  'ledger_credit_moves':
      '#2380 — the append-only record of a payment credit moved to the member '
          'who paid; it records who moved it (a member) but is an accounting '
          'history of the space, and both members\' entries are ledger rows, '
          'exported with the ledger',
  'bank_line_unreconciliations':
      '#2380 — the append-only record of a reconciliation of money out undone; '
          'it records who undid it (a member) but is an accounting history of '
          'the space, not the person\'s own data',
  'purchase_commitment_matches':
      '#2575 — the append-only link from a lease\'s expected rent to the bill '
          'lines that replaced it; it records who linked it (a member) but is '
          'an accounting history of the space, not the person\'s own data',
  'standalone_invoice_drafts':
      '#4165 — a seller\'s unissued working draft: it names the customer only '
          'by member id and holds nothing about them but the lines the seller '
          'typed; the issued invoice, which is the record, is exported',
  'financial_command_receipts':
      '#2585 — technical recovery state of a financial command attempt (a '
          'request id, a digest and the invoice or event it made); the '
          'invoice and the event are exported themselves',
  'readiness_acknowledgements':
      'a configurator\'s own "later" on a setup-checklist section (#1636): '
          'which step of a space\'s setup waits, never anything about the '
          'person, and it lapses by itself once the section changes',
  'platform_admins':
      'who administers the platform — not the subject\'s data, and '
          'disclosing it would name other people',
  'instance_delegates':
      '#1829 — who the instance owner named to run installation-wide setup: '
          'an authority row, shown by name to everyone as the people '
          'responsible, never the subject\'s own data',
  'instance_notices':
      '#2145 — what the installation told an instance operator (an '
          'assistant waiting for approval, an operator grant): an authority '
          'inbox that names OTHER people and clients, never the subject\'s '
          'own data; read notices are deleted after 90 days',
  'platform_access_log':
      'the platform owner\'s audit of their own access; the subject\'s '
          'equivalent is data_access_log, which IS exported',
  'account_badge_pins':
      '#1833 — the bcrypt hash of the badge sign-in PIN: a credential, '
          'and an offline-guessable one; the export says nothing more '
          'about it than the profile did before it moved (0319)',
  'push_endpoints':
      'a device token, rotated by the OS and useless outside a live '
          'install; exporting it would hand over a credential',
  'managed_identities':
      'a managed profile belongs to the workspace until it is claimed; '
          'once claimed, the profile itself is exported',
  'conversation_participants':
      'membership of a thread is implied by the messages, which are '
          'exported; the row itself names the OTHER participants',
  'expense_schedules':
      'a workspace cost, which names a member only as whoever entered it',
  'expense_occurrences':
      'as above — an instance of a workspace cost, not personal data',
  'reservation_origins':
      'the channel a booking came through (#2145: which assistant, which '
          'request), kept as the MCP audit; the RESERVATION is exported',
  'reservation_requests':
      '#1241 — the dedup key an offline replay is matched on. It holds a '
          'member id, a client-generated uuid and a pointer to the '
          'reservation, and the RESERVATION is exported; the row itself '
          'says only that the app asked twice',
  'personal_invoice_groups':
      '#3556 (0801) — a person\'s own filing of invoices on their personal '
          'home, about no workspace: export_my_data is keyed by a workspace; '
          'the groups are in export_my_personal_data_v1 (invoice_groups)',
  'personal_invoice_group_items':
      '#3556 (0801) — the invoices a personal group names, by reference: '
          'exported with their group in export_my_personal_data_v1',
  'membership_facts':
      '#2563 C2 — a personal home\'s verified copy of a membership the '
          'workspace\'s own installation asserted. export_my_data is keyed '
          'by a workspace this home does not host; the person\'s own facts '
          'are in export_my_personal_data_v1 (workspace_refs: status and '
          'freshness), and no other person\'s fact is exported',
  'counter_payment_reversals':
      '#5031 (1174) — the record of a payment of an invoice reversed at the '
          'till: the business\'s accounting history, naming the cashier who '
          'reversed it as a reference only. The customer\'s own credit and its '
          'refund are ledger rows, exported with the ledger',
  'counter_receipt_copies':
      '#4476 (0966) — the copies of a counter receipt printed again: the '
          'business\'s record that a copy exists, with the member who printed '
          'it as a reference only. It is in the workspace records export with '
          'the receipts; an erasure leaves the member row exited and cleared, so '
          'the count of copies stays and the reference names no one',
};


/// What `export_my_data` returns today.
const Set<String> _exported = {
  // #1791: private account controls, employment and own conversations.
  'account_contact_settings', 'member_public_contact', 'member_employment',
  'account_conversations', 'account_messages', 'public_directory_sources',
  'account_field_audience', 'account_field_audience_spaces', // #1823: own visibility choices.
  'account_about', // #1823: own profession and bio.
  'presence', // #3123: the last-seen heartbeat, moved out of profiles.
  'profile_birthdays', // #3278 (0669): the birthday, moved out of profiles.
  'workspace_applications', // #1791: account ownership of the subject's requests.
  'workspace_application_messages', // #1791: own replies and admission discussions.
  'member_preference_overrides', // #1791: own scoped preferences accompany the profile.
  'members',
  'privacy_notice_acknowledgments', // #1914: which notice versions the person acknowledged.
  'rights_requests', // #1915: the person's own rights requests and their outcome.
  'account_blocks', // 0387: the blocks the person set (anchored patch).
  'tax_exemption_certificates', // 0434: the customer's own exemption certificates (anchored patch).
  'class_teacher_opt_ins', // #4997: their consent to be listed as a teacher, without the account id (anchored patch).
  'class_guest_keys', // #4997: that a guest key links them to a business, never the key (anchored patch).
  'account_public_profiles', // 0389: whether I published my public profile (anchored patch).
  'public_person_cards', // 0390: what my published profile shows (anchored patch).
  'account_group_members', 'account_group_messages', // 0384: my groups, my memberships and what I wrote (anchored patch).
  'message_reactions', 'message_stars', // 0382: the person's own reactions and bookmarks (anchored patch).
  'workspace_favorites', 'workspace_ratings', // #2185: own marks on workspaces (0376).
  'resource_favorites', 'resource_ratings', // #2185: own marks on places (0374, anchored patch).
  'bi_views', // #1923 C: the Web-BI views the person saved (0350, anchored patch).
  // #1287 — which roles this member was given, and when. 0247 adds the
  // key by an anchored patch, not a restatement.
  'workspace_role_members',
  // #1288 — the answers this member gave to the workspace's own
  // questions, with the question in every language it was asked. 0248.
  'workspace_field_values',
  // #1238 — the six the export was missing, added by migration 0209.
  'price_negotiations',
  'quota_extensions',
  'usage_records',
  'payment_intents',
  'event_decisions',
  'member_badges',
  'profiles',
  'reservations',
  'ledger_entries',
  'invoices',
  'member_notes',
  'events',
  'data_access_log',
  // #1279 — carnets.
  'member_credits',
  // #3858 — the member's own dated plan changes and pauses (0766, anchored patch).
  'member_term_changes',
  'member_period_terms',
  'session_bookings', 'session_enrolments', 'session_notices', // #3632 (1080): their sessions and what they were told.
  'session_entitlements', 'session_subscriptions', // #3633 (1081): what they hold.
  'session_notice_choices', 'session_notice_deliveries', // #3639 (1166): which notices they chose, how each reached them.
};

Set<String> _tablesWithAMemberColumn() {
  final found = <String>{};
  final create = RegExp(
    r'create table (?:if not exists )?public\.(\w+)\s*\((.*?)\n\);',
    caseSensitive: false,
    dotAll: true,
  );
  final column = RegExp(
    r'\b(member_id|user_id|from_member_id|subject_member_id|actor_member_id)\b',
    caseSensitive: false,
  );
  final files = sqlFiles('supabase/migrations');
  for (final f in files) {
    if (!f.path.endsWith('.sql')) continue;
    for (final m in create.allMatches(f.readAsStringSync())) {
      if (column.hasMatch(m.group(2)!)) found.add(m.group(1)!);
    }
  }
  return found;
}

void main() {
  test('every table holding a member\'s data is exported, or exempt with '
      'a reason', () {
    final carrying = _tablesWithAMemberColumn();
    final undecided =
        carrying.difference(_exported).difference(_notExported.keys.toSet());
    expect(
      undecided,
      isEmpty,
      reason: 'these tables carry a member or user column and are neither '
          'in the GDPR export nor on the exempt list. A subject-access '
          'right is not "most of your data": add the table to '
          'export_my_data, or to _notExported with the reason it is not '
          'the subject\'s:\n${undecided.join('\n')}',
    );
  });

  test('the exempt list has not gone stale', () {
    final carrying = _tablesWithAMemberColumn();
    final gone = _notExported.keys.where((t) => !carrying.contains(t));
    expect(gone, isEmpty,
        reason: 'these no longer carry a member column — delete them from '
            '_notExported: ${gone.join(', ')}');
  });

  test('what the export claims to return is what the SQL returns', () {
    final fn = _latestExportBody();
    expect(fn, isNotEmpty, reason: 'no export_my_data found in migrations');
    for (final table in _exported) {
      expect(fn, contains(table),
          reason: '_exported names $table; export_my_data does not read it');
    }
  });
}
