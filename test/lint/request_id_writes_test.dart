// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5143 -- the server functions the app calls that file a row of money, stock or a booking (a request, a charge, an
// invoice, a ledger entry, a reservation) and take no request id: called twice -- a second press, a retry after a lost
// answer -- they may file twice. Each one is listed with why that is acceptable today, or that it is still to do.
//
// The list may only shrink: a new function of that kind takes a request id (`p_request_id`, through
// `command_request_begin`/`_end`), and a function that gained one leaves the list. A "to do" becomes its own issue
// when someone shows its second effect; none is changed here.
//
// What is read: every `.rpc('name'` in lib/ outside the Demo, and the snapshot of that function under
// supabase/schema/functions/ (written from the database, never by hand): its parameters, and whether its body
// inserts into one of [_filedTables].
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The tables whose rows are money, stock or a booking, or a request that becomes one.
const _filedTables = [
  'events',
  'ledger_entries',
  'invoices',
  'invoice_lines',
  'invoice_matches',
  'reservations',
  'reservation_charges',
  'stock_movements',
  'payment_intents',
  'member_packages',
  'expense_occurrences',
  'quota_extensions',
  'purchase_orders',
  'purchase_documents',
];

/// A second call is refused by what the first one left (a pending request, a decided event, an overlap, a unique
/// row): it cannot file twice.
const _refusedByState = 'a second call is refused by its state';

/// A second call files a second row; nothing refuses it yet.
const _toDo = 'to do';

const _withoutRequestId = <String, String>{
  'admin_create_reservation_for': _refusedByState, // the place is taken by the first reservation
  'confirm_expense_occurrence': _refusedByState, // an occurrence already handled is refused
  'create_expense_schedule': _toDo,
  'create_invoice': _refusedByState, // a period already invoiced for the member is refused
  'create_series': _refusedByState, // a period already reserved is refused
  'join_workspace': _refusedByState, // an existing member is refused
  'kiosk_act': _refusedByState, // a seat already checked in is refused
  'propose_price_negotiation': _refusedByState, // a proposal already awaiting validation is refused
  'record_invoice_reminder': _toDo,
  'record_privacy_incident': _toDo,
  'request_house_membership': _refusedByState, // a request already asking is refused
  'request_invoice_issue': _toDo,
  'request_invoice_void': _toDo,
  'request_invoice_writeoff': _refusedByState, // an invoice already cancelled or mapped is refused
  'request_payment_term_profile_change': _refusedByState, // the request before it expires, so one waits
  'request_payment_terms_change': _refusedByState, // the request before it expires, so one waits
  'request_quota_extension': _toDo,
  'request_refund': _toDo,
  'request_reservation_deletion': _refusedByState, // the request before it expires, so one waits
  'request_role_change': _toDo,
  'request_subscription_change': _toDo,
  'request_usage_correction': _refusedByState, // a correction already requested is refused
  'request_usage_record_delete': _toDo,
  'respond_to_event': _refusedByState, // an event already decided is refused
  'supplier_party_link_v1': _refusedByState, // a link that stands changes nothing
  'supplier_party_unlink_v1': _refusedByState, // a supplier without a link changes nothing
  'sweep_payment_reminders': _refusedByState, // a level already sent is not sent again
};

final _rpcCall = RegExp(r"\.rpc(?:<[^>]*>)?\(\s*'([a-z0-9_]+)'");
final _inserts = RegExp(
  r'insert\s+into\s+(?:public\.)?(' + _filedTables.join('|') + r')\b',
  caseSensitive: false,
);

/// The functions called in [sources] (path -> text; the Demo left out) that insert into a filed table and take no
/// request id, by the text of their snapshot ([snapshot] answers null for a function without one).
Set<String> filingWithoutRequestId(Map<String, String> sources, String? Function(String name) snapshot) {
  final called = <String>{
    for (final MapEntry(key: path, value: text) in sources.entries)
      if (!path.contains('/core/demo/')) ..._rpcCall.allMatches(text).map((m) => m.group(1)!),
  };
  final found = <String>{};
  for (final name in called) {
    final text = snapshot(name);
    if (text == null) continue;
    final cut = text.indexOf(r'AS $function$');
    final head = cut < 0 ? text : text.substring(0, cut);
    if (head.contains('p_request_id')) continue;
    if (_inserts.hasMatch(text)) found.add(name);
  }
  return found;
}

String? _snapshotOf(String name) {
  final file = File('supabase/schema/functions/$name.sql');
  return file.existsSync() ? file.readAsStringSync() : null;
}

/// The text of each call of a guard in [source], from the guard's name to its closing bracket.
Iterable<String> guardedCalls(String source) sync* {
  for (final start in RegExp(r'(?<!> )\b(?:guardSave|runGuarded)\(').allMatches(source)) {
    var depth = 1;
    var end = start.end;
    while (depth > 0 && end < source.length) {
      if (source[end] == '(') depth++;
      if (source[end] == ')') depth--;
      end++;
    }
    yield source.substring(start.start, end);
  }
}

/// Whether [call], a guarded write, uses a request id that it neither draws itself nor names to the guard.
bool hidesItsRequestId(String call) {
  final keeps = RegExp(r'\b_?requestId(?:Of)?\b|\bidFor\(|\bid\)').hasMatch(call) && call.contains('equestId');
  if (!keeps || call.contains('newRequestId()') && !call.contains('_requestId') || call.contains('sentRequests.send(')) return false;
  final names = RegExp(r"message:(?:[^']|'(?:[^'\\]|\\.)*')*?,\s*requestId:").hasMatch(call);
  return !names;
}

void main() {
  test('a guarded write that keeps its request id over a repeat names it to the guard, which then never says of a '
      'stopped repeat that nothing was saved', () {
    expect([
      for (final f in handWrittenDartFiles('lib'))
        if (!f.path.endsWith('core/trace/guarded.dart'))
          for (final call in guardedCalls(f.readAsStringSync()))
            if (hidesItsRequestId(call)) '${f.path}: ${RegExp("message:[^,]*").firstMatch(call)?.group(0)}',
    ], isEmpty, reason: 'give the guard `requestId:` right after `message:`');
  });

  test('a planted guarded write that hides its request id is found; one that names or draws it is not', () {
    expect(hidesItsRequestId("guardSave(message: 'x', action: () => save(requestId))"), isTrue);
    expect(hidesItsRequestId("guardSave(message: 'x', requestId: requestId, action: () => save(requestId))"), isFalse);
    expect(hidesItsRequestId("guardSave(message: 'x', action: () => save(newRequestId()))"), isFalse);
    expect(guardedCalls("a(); runGuarded(b(c), 'd'); e()"), ["runGuarded(b(c), 'd')"]);
  });

  test('every function the app calls that files money, stock or a booking takes a request id, or is listed with its '
      'reason; the list only shrinks (#5143)', () {
    final found = filingWithoutRequestId(
      {for (final f in handWrittenDartFiles('lib')) f.path: f.readAsStringSync()},
      _snapshotOf,
    );
    final unlisted = found.difference(_withoutRequestId.keys.toSet()).toList()..sort();
    final gone = _withoutRequestId.keys.toSet().difference(found).toList()..sort();
    expect(
      unlisted,
      isEmpty,
      reason: 'these file a row and take no request id: give each `p_request_id` '
          '(command_request_begin/_end) and call it with one',
    );
    expect(gone, isEmpty, reason: 'these take a request id now, or are no longer called: remove them from the list');
  });

  test('each listed function says why', () {
    for (final MapEntry(key: name, value: reason) in _withoutRequestId.entries) {
      expect([_refusedByState, _toDo], contains(reason), reason: name);
    }
  });

  test('a planted function that files an event without a request id is found, and with one is not', () {
    const body = r' AS $function$ insert into public.events values (1); $function$';
    final snapshots = {
      'file_twice': 'CREATE FUNCTION public.file_twice(p_workspace_id uuid)$body',
      'file_once': 'CREATE FUNCTION public.file_once(p_request_id uuid)$body',
    };
    final sources = {
      'lib/a.dart': "client.rpc<dynamic>('file_twice'); client.rpc('file_once'); client.rpc('no_snapshot');",
      'lib/core/demo/b.dart': "client.rpc('demo_only');",
    };
    expect(filingWithoutRequestId(sources, (name) => snapshots[name]), {'file_twice'});
  });
}
