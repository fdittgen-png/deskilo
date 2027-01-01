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
//
// #4352 — since [_rowsFrom] a table the export reads whole is a ROW of
// `personal_export_tables`, carried between the personal export row markers
// of the migration that adds it; this test reads every block, in migration
// order, as the exported set, and no later migration restates or patches
// `export_my_data` (as feature_registry_sql_test holds `feature_registry()`).

import 'package:flutter_test/flutter_test.dart';
import 'lint_sources.dart';

/// The migration that makes the personal export rows: from it on, nothing restates or patches the function.
const _rowsFrom = '1180';

const _rowsBegin = '-- BEGIN PERSONAL EXPORT ROWS';
const _rowsEnd = '-- END PERSONAL EXPORT ROWS';
final _row = RegExp(r"^\('([a-z_][a-z0-9_]*)', '([a-z_][a-z0-9_]*)', '([a-z_][a-z0-9_]*)', '([a-z_]+)'\)", multiLine: true);
final _rowDeleted = RegExp(r"delete from public\.personal_export_tables where export_key = '([a-z_][a-z0-9_]*)'");

/// Key → table of the rows [sources] (migration texts, in order) leave in `personal_export_tables`: every block between
/// the markers, a deleted key leaving the set.
Map<String, String> personalExportRows(Iterable<String> sources) {
  final rows = <String, String>{};
  for (final sql in sources) {
    var from = 0;
    while (true) {
      final begin = sql.indexOf(_rowsBegin, from);
      if (begin < 0) break;
      final end = sql.indexOf(_rowsEnd, begin);
      final block = end < 0 ? sql.substring(begin) : sql.substring(begin, end);
      for (final m in _rowDeleted.allMatches(block)) {
        rows.remove(m.group(1));
      }
      for (final m in _row.allMatches(block)) {
        rows[m.group(1)!] = m.group(2)!;
      }
      from = end < 0 ? sql.length : end;
    }
  }
  return rows;
}

/// The migrations after [_rowsFrom] that restate or patch `export_my_data`: [sources] maps a four-digit number to its text.
List<String> exportRestatementsAfterRows(Map<String, String> sources) => [
  for (final MapEntry(:key, :value) in sources.entries)
    if (key.compareTo(_rowsFrom) > 0 &&
        (RegExp(r'create\s+or\s+replace\s+function\s+public\.export_my_data\s*\(', caseSensitive: false).hasMatch(value) ||
            value.contains("pg_get_functiondef('public.export_my_data")))
      key,
]..sort();

Map<String, String> _migrations() => {
  for (final f in sqlFiles('supabase/migrations')) f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
};

/// The tables the personal export rows name, accumulated over every migration.
Set<String> _rowTables() {
  final sources = _migrations();
  return personalExportRows([for (final k in sources.keys.toList()..sort()) sources[k]!]).values.toSet();
}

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
    final at = sql.toLowerCase().indexOf(
        'create or replace function public.export_my_data');
    if (at >= 0) {
      final ends = [r'$$;', r'$function$;'].map((e) => sql.indexOf(e, at)).where((e) => e >= 0).toList()..sort();
      body = ends.isEmpty ? sql.substring(at) : sql.substring(at, ends.first);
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
  'business_move_codes': 'the code with which the person takes their membership to the server the business moved to: they read it with '
      'business_move_code_v1, and a file of exported data that opens a membership would be a danger to them',
  'business_move_tries': 'how many wrong codes of a move an account gave within the hour: a brake on guessing, with nothing else about them',
  'business_move_owner_codes': 'the print of a code the owner made so that somebody can take a member record, and which account used it: '
      'a key to a membership, with nothing else about them',
  'business_move_before': 'how the member record and the empty fields of the profile were before the person came with a code, kept for '
      'thirty days to undo it: the record and the profile themselves are exported',
  'business_move_undone': 'that the business ended the membership and why, in the words of the owner about somebody who is no member any '
      'more: the person reads in the app that it ended and is sent to the business for the rest',
  'moved_people': 'which account of a server the business left belongs to which member here: a number the person never saw, '
      'with nothing else about them; what they did and own is exported from the tables it stands in',
  'session_practitioner_accounts': 'who linked a teacher to the person\'s account, and since when: kept for the server\'s own rule '
      'on client records; the classes the person gives are read as their own, and the notice of the link is in their account',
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
  'customer_contacts':
      'the persons a business knows at one of its billing customers, keyed by '
          'that customer\'s subject. Neither the customer nor the person has an '
          'account here, so no export_my_data call is theirs; a rights request is '
          'answered by the space (record_rights_request) from the workspace records '
          'export, which carries this table (1250), and the space erases a person '
          'with customer_contact_erase_v1',
  'sales_policy_overrides':
      'whether the business allows orders of a billing customer to be delivered '
          'in parts, keyed by that customer\'s subject. A customer has no account '
          'here, so no export_my_data call is theirs; a rights request is '
          'answered by the space (record_rights_request) from the workspace '
          'records export, which carries this table',
  'billing_parties':
      '#4164 A1 — the billed name, address, tax identifiers and contact the '
          'business holds for a customer it invoices. A customer-only subject '
          'has no account, so no export_my_data call is theirs; a rights request '
          'is answered by the space (record_rights_request) from the workspace '
          'records export, which carries this table (0825); the name and '
          'address are already on each invoice the person is billed on',
  'remote_business_links':
      'that a customer or supplier of the business is a business on another server, with what that business says of itself; '
          'it is read by those of the space who look after customers or suppliers, and no account belongs to it',
  'remote_link_invitations':
      'an invitation of the space to a business on another server: which customer or supplier it is for and who made it, '
          'for as long as it is open; its ticket is a secret and is never exported',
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
  'till_deposit_matches':
      'money a till brought to the bank; the member column names who matched it, not whose data it is',
  'till_card_matches':
      'card takings of the till the bank paid; the member column names who matched them, not whose data it is',
  'bank_line_recorded_parts':
      'payments recorded by hand that a payout holds; the member column names who matched them, not whose data it is',
  'till_bill_payments':
      'which payment a paid-out of the till made; the member column names who recorded it, not whose data it is',
  'purchase_supplier_refunds':
      'money a supplier paid back; the member column names who matched it, not whose data it is',
  'bank_line_unlinks':
      'BK1 of #5136 — the append-only record of such a movement detached, with '
          'its reason; it names who detached it (a member) but is an accounting '
          'history of the space',
  'bank_line_unmatches':
      '#2380 — the append-only record of a match of money in undone; it records '
          'who undid it (a member) but is an accounting history of the space, '
          'not the person\'s own data',
  'ledger_charge_moves':
      'the record of a charge put onto the next bill: it names three ledger entries, their person and who did it, and the '
          'entries themselves are exported',
  'ledger_credit_moves':
      '#2380 — the append-only record of a payment credit moved to the member '
          'who paid; it records who moved it (a member) but is an accounting '
          'history of the space, and both members\' entries are ledger rows, '
          'exported with the ledger',
  'bank_line_closures':
      '#5136 — the append-only record of a bank movement set aside or marked '
          'as a provider\'s payout arriving; it names who decided (a member) '
          'but is an accounting history of the space, and posts nothing',
  'bank_line_customer_payments':
      '#5136 — the append-only record of money in taken as a customer\'s '
          'payment with no invoice; it names who took it (a member) but is an '
          'accounting history of the space, and the payment is a ledger row, '
          'exported with the ledger',
  'bank_line_links':
      'BK1 of #5136 — the append-only record of a bank movement attached to a '
          'payment a customer declared, or to a refund paid on a credit note; it '
          'names who attached it (a member) but is an accounting history of the '
          'space, and posts nothing',
  'bank_line_pairs':
      '#5285 — the append-only record of two bank movements paired as a '
          'transfer between the business\'s own accounts; it names who paired '
          'them (a member) but is an accounting history of the space, and posts '
          'nothing',
  'bank_line_payment_reversals':
      '#5136 — the append-only record of such a payment taken back; it names '
          'who took it back (a member) but is an accounting history of the '
          'space, and both entries are ledger rows, exported with the ledger',
  'bank_line_payments':
      '#5202 — the further payments out one bank movement carries; it names '
          'who mapped it (a member) but is an accounting history of the space, '
          'and the payments are exported with the payments made',
  'bank_line_entries':
      'the costs and the income booked from a bank movement without a bill; it '
          'names who booked them (a member) but is an accounting history of the '
          'space, exported whole with it',
  'bank_line_receipts':
      'the further payments of customers one bank movement carries; it names '
          'the customer and who recorded it (members) but is an accounting '
          'history of the space, and the payments are ledger rows, exported '
          'with the ledger',
  'bank_line_reopenings':
      '#5136 — the append-only record of such a movement reopened, with its '
          'reason; it names who reopened it (a member) but is an accounting '
          'history of the space',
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


/// The tables `export_my_data`'s own code reads: a key that joins, renames,
/// leaves a column out or answers one object. A table read whole is a row of
/// `personal_export_tables` instead (#4352), never an entry here.
const Set<String> _exported = {
  // #1791: private account controls and own conversations.
  'account_contact_settings', 'account_conversations', 'account_messages',
  'account_about', // #1823: own profession and bio.
  'presence', // #3123: the last-seen heartbeat, moved out of profiles.
  'profile_birthdays', // #3278 (0669): the birthday, moved out of profiles.
  'workspace_application_messages', // #1791: own replies and admission discussions.
  'member_preference_overrides', // #1791: own scoped preferences accompany the profile.
  'directory_people', // the person's own preferences.
  'members',
  'privacy_notice_acknowledgments', // #1914: which notice versions the person acknowledged.
  'rights_requests', // #1915: the person's own rights requests and their outcome, without who decided.
  'class_teacher_opt_ins', // #4997: their consent to be listed as a teacher, without the account id.
  'class_guest_keys', // #4997: that a guest key links them to a business, never the key.
  'workspace_favorites', 'workspace_ratings', // #2185: own marks on workspaces (0376).
  'resource_favorites', 'resource_ratings', // #2185: own marks on places (0374).
  'bi_views', // #1923 C: the Web-BI views the person saved (0350).
  // #1287 — which roles this member was given, and when (0247).
  'workspace_role_members',
  // #1288 — the answers this member gave to the workspace's own
  // questions, with the question in every language it was asked. 0248.
  'workspace_field_values',
  'member_badges',
  'profiles',
  'events',
  'member_credit_uses', // #1279: the uses of their carnets.
  // #3633 (1081): the uses and freezes of what they hold, the months and changes of their subscriptions.
  'session_entitlement_uses', 'session_entitlement_freezes',
  'session_subscription_periods', 'session_subscription_changes',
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
    final undecided = carrying
        .difference(_exported)
        .difference(_rowTables())
        .difference(_notExported.keys.toSet());
    expect(
      undecided,
      isEmpty,
      reason: 'these tables carry a member or user column and are neither '
          'in the GDPR export nor on the exempt list. A subject-access '
          'right is not "most of your data": append its row between the '
          'personal export row markers ($_rowsFrom), or add it to '
          '_notExported with the reason it is not the subject\'s:\n'
          '${undecided.join('\n')}',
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

  test('#4352 a table is a row once: never also code, never also exempt, and it exists', () {
    final sources = _migrations();
    final rows = personalExportRows([for (final k in sources.keys.toList()..sort()) sources[k]!]);
    expect(rows, isNotEmpty, reason: 'no personal export rows found ($_rowsFrom)');
    final tables = rows.values.toSet();
    expect(tables.intersection(_exported), isEmpty, reason: 'a row-backed table is not listed as code in _exported');
    expect(tables.intersection(_notExported.keys.toSet()), isEmpty, reason: 'a row-backed table is exported, not exempt');
    final created = RegExp(r'create table (?:if not exists )?public\.(\w+)', caseSensitive: false);
    final all = {for (final s in sources.values) for (final m in created.allMatches(s)) m.group(1)!};
    expect(tables.difference(all), isEmpty, reason: 'a row names a table no migration creates');
    final body = _latestExportBody();
    expect([for (final k in rows.keys) if (body.contains("'$k',")) k], isEmpty,
        reason: 'a row\'s key is also a key the function\'s code writes');
  });

  test('#4352 no migration after $_rowsFrom restates or patches export_my_data: a personal table is a row', () {
    expect(exportRestatementsAfterRows(_migrations()), isEmpty,
        reason: 'append the table\'s row between the personal export row markers instead ($_rowsFrom)');
  });

  test('#4352 the row reader and the restatement guard can fail', () {
    const block = '''
$_rowsBegin
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('ledger', 'ledger_entries', 'member_id', 'member'),
('stars', 'message_stars', 'user_id', 'account');
$_rowsEnd''';
    expect(personalExportRows([block]), {'ledger': 'ledger_entries', 'stars': 'message_stars'});
    expect(
        personalExportRows([block, "$_rowsBegin\ndelete from public.personal_export_tables where export_key = 'stars';\n$_rowsEnd"]),
        {'ledger': 'ledger_entries'});
    expect(personalExportRows(["('x', 'y', 'z', 'member')"]), isEmpty, reason: 'only rows between the markers count');
    final later = (int.parse(_rowsFrom) + 1).toString().padLeft(4, '0');
    expect(exportRestatementsAfterRows({later: 'CREATE OR REPLACE FUNCTION public.export_my_data(p_workspace_id uuid)'}), [later]);
    expect(exportRestatementsAfterRows({later: "v_def text := pg_get_functiondef('public.export_my_data(uuid)'::regprocedure);"}),
        [later]);
    expect(exportRestatementsAfterRows({_rowsFrom: 'create or replace function public.export_my_data(p uuid)'}), isEmpty);
  });
}
