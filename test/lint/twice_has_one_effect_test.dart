// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A write sent twice, or by two people, has one effect. Every function that somebody outside the database may call and
// that writes money, stock, places or entitlements stands in twice_has_one_effect.txt with its proof: a request id that
// is answered again, a lock, a key or a state that refuses the repeat, or that nothing refuses it yet.
//
// What is read: the snapshots of the functions (supabase/schema/functions/, written from the database) and the contract
// (assets/instance/contract.txt: who may execute what). A function counts when it writes one of [_tables] itself or
// through a function it calls, by name. A write that only a trigger makes is not followed. request_id_writes_test.dart
// looks at the calls of the app; this file looks at everything that may be called.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The tables whose rows or figures are money, stock, a place or an entitlement, or a request or draft that becomes one.
///
/// Left out: the stores of request ids (command_request, purchase_requests, session_requests, reservation_requests),
/// which are the proof itself; prices and offers (fee_bands, rental fees, packages, products), which charge nobody until
/// a listed table is written; the journals and signatures of the till and the filings of e-invoices and VAT, which follow
/// a listed document; and billing_runs, the record that a run took place.
final _tables =
    'ledger_entries ledger_charge_moves ledger_credit_moves invoices invoice_matches invoice_match_payments '
    'invoice_match_history invoice_issue_notices credit_note_refunds counter_receipts counter_receipt_lines '
    'counter_tenders counter_refunds counter_payment_reversals counter_cash_entries counter_day_closes '
    'counter_offline_sales counter_till_sessions counter_goods_short counter_grand_totals till_bill_payments '
    'till_card_matches till_deposit_matches payment_intents payment_adjustments payment_adjustment_answers '
    'outgoing_payments provider_payouts provider_settlement_costs bank_statements bank_statement_lines '
    'bank_line_payments bank_line_receipts bank_line_entries bank_line_customer_payments bank_line_links '
    'bank_line_payment_reversals bank_line_closures bank_line_pairs expense_schedules expense_occurrences '
    'expense_repartitions quota_extensions member_credits member_credit_uses purchase_documents purchase_lines '
    'purchase_obligations purchase_orders purchase_order_lines purchase_order_receipts '
    'purchase_order_receipt_lines purchase_settlement_allocations purchase_supplier_credits '
    'purchase_supplier_refunds purchase_commitment_matches customer_quotes customer_quote_revisions '
    'customer_quote_conversions customer_quote_decisions customer_quote_deposits customer_orders '
    'customer_order_revisions customer_order_invoicings customer_order_payments interworkspace_orders '
    'interworkspace_deliveries interworkspace_changes remote_orders standalone_invoice_drafts '
    'personal_invoice_groups lease_terms lease_settlements premises_leases member_term_changes '
    'member_period_terms price_negotiations reservations reservation_charges session_room_reservations '
    'session_room_hires session_room_hire_charges session_bookings session_deposits session_enrolments '
    'session_entitlements session_entitlement_uses session_entitlement_freezes session_fee_statements '
    'session_fee_lines session_join_requests session_place_purchases session_sale_allocations '
    'session_subscriptions session_subscription_periods session_subscription_changes guest_passes '
    'guest_participations stock_balances stock_movements stock_lots stock_units stock_counts stock_returns '
    'stock_reversals stock_repacks stock_repack_lines stock_transfers stock_transfer_lines '
    'stock_receipt_allocations stock_handling_units stock_tagged_units goods_deliveries goods_delivery_lines '
    'goods_delivery_movements goods_again_credited service_fulfilments service_fulfilment_transitions '
    'service_fulfilment_invoice_links usage_records events project_entries project_milestones'
        .split(' ')
        .toSet();

/// Tables where only a new row counts: a new member is charged a plan, a changed one is no second member.
const _newRowsOnly = {'members'};

/// What a proof may be; the head of the list says what each means.
const _kinds = {'request', 'state', 'same', 'job', 'check', 'none'};

/// How many entries have no proof. It may only go down: whoever repairs one lowers it.
const _withoutProof = 22;

/// What the contract says of a function: who may execute it, and whether it is the function of a trigger.
typedef Rights = ({Set<String> roles, bool trigger});

/// One line of the list.
typedef Proof = ({String name, String kind, String sentence, String test});

/// The entries of the list in [text], without its head.
List<Proof> readProofs(String text) => [
  for (final line in text.split('\n'))
    if (line.isNotEmpty && !line.startsWith('#'))
      if (line.split(' | ') case [final name, final kind, final sentence, final test])
        (name: name, kind: kind, sentence: sentence, test: test)
      else
        throw FormatException('four parts, separated by " | "', line),
];

/// The rights of every function in the [contract], by name; functions of one name are taken together.
Map<String, Rights> readRights(String contract) {
  final found = <String, Rights>{};
  final routine = RegExp(r'^routine public\.([a-z0-9_]+)\(.*\) -> (.*?) \| .*\| exec:(\S*) \|', multiLine: true);
  for (final m in routine.allMatches(contract)) {
    final before = found[m[1]!];
    found[m[1]!] = (
      roles: {...?before?.roles, ...m[3]!.split(',')},
      trigger: m[2]!.contains('trigger'),
    );
  }
  return found;
}

/// The names of the functions that write one of [_tables], themselves or through a function they call. [snapshots] holds
/// the text of every function by its name.
Set<String> writers(Map<String, String> snapshots) {
  final write = RegExp(
    r'\b(insert\s+into|update|delete\s+from|merge\s+into)\s+(?:only\s+)?(?:public\.)?([a-z0-9_]+)',
    caseSensitive: false,
  );
  final callers = <String, Set<String>>{};
  final open = <String>[];
  for (final MapEntry(key: name, value: text) in snapshots.entries) {
    final body = _withoutComments(text);
    for (final called in _calls(name, body, snapshots.keys)) {
      (callers[called] ??= {}).add(name);
    }
    final direct = write.allMatches(body).any(
      (m) => _tables.contains(m[2]) || _newRowsOnly.contains(m[2]) && m[1]!.toLowerCase().startsWith('insert'),
    );
    if (direct) open.add(name);
  }
  final found = open.toSet();
  while (open.isNotEmpty) {
    for (final caller in callers[open.removeLast()] ?? const <String>{}) {
      if (found.add(caller)) open.add(caller);
    }
  }
  return found;
}

/// [text] without its comments, which name functions and tables they do not touch.
String _withoutComments(String text) =>
    text.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ' ').replaceAll(RegExp(r'--[^\n]*'), '');

final _call = RegExp(r'\b([a-z][a-z0-9_]*)\s*\(');
final _builtName = RegExp(r"'([a-z_]+_)'\s*\|\|");

/// The functions among [all] that the [body] of [name] calls: by name, or by a name it puts together from a prefix
/// (the tools of the assistant are called that way).
Set<String> _calls(String name, String body, Iterable<String> all) {
  final known = all is Set<String> ? all : all.toSet();
  final prefixes = body.contains('public.%I(') ? _builtName.allMatches(body).map((m) => m[1]!).toSet() : const <String>{};
  return {
    for (final m in _call.allMatches(body))
      if (m[1] != name && known.contains(m[1])) m[1]!,
    if (prefixes.isNotEmpty)
      for (final other in known)
        if (other != name && prefixes.any(other.startsWith)) other,
  };
}

/// The writers that somebody outside the database starts: a person (anon, authenticated), or the server (service_role)
/// where an Edge Function or a scheduled run names it in [named], or where no other function calls it. The rest are
/// steps of these and are proven with them.
Set<String> entryPoints(Map<String, String> snapshots, Map<String, Rights> rights, Set<String> named) {
  final called = {
    for (final MapEntry(key: name, value: text) in snapshots.entries)
      ..._calls(name, _withoutComments(text), snapshots.keys),
  };
  return {
    for (final name in writers(snapshots))
      if (rights[name] case final r? when !r.trigger)
        if (r.roles.contains('anon') ||
            r.roles.contains('authenticated') ||
            r.roles.contains('service_role') && (named.contains(name) || !called.contains(name)))
          name,
  };
}

/// Every word in quotes in the Edge Functions, and every function a scheduled run starts.
Set<String> _namedByServer() {
  final quoted = RegExp('[\'"`]([a-z][a-z0-9_]+)[\'"`]');
  final scheduled = RegExp(r'cron\.schedule\((.{0,400}?)\)\s*;', dotAll: true);
  final started = RegExp(r'public\.([a-z0-9_]+)\(');
  return {
    for (final f in Directory('supabase/functions').listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.ts') && !f.path.contains('test'))
        for (final m in quoted.allMatches(f.readAsStringSync())) m[1]!,
    for (final f in Directory('supabase/migrations').listSync().whereType<File>())
      if (f.path.endsWith('.sql'))
        for (final m in scheduled.allMatches(f.readAsStringSync()))
          for (final s in started.allMatches(m[1]!)) s[1]!,
  };
}

/// The snapshot of every function, by its name.
Map<String, String> _snapshots() => {
  for (final f in Directory('supabase/schema/functions').listSync().whereType<File>())
    if (f.path.endsWith('.sql')) f.uri.pathSegments.last.replaceFirst('.sql', ''): f.readAsStringSync(),
};

void main() {
  final proofs = readProofs(File('test/lint/twice_has_one_effect.txt').readAsStringSync());

  test('every function that may be called and writes money, stock, places or entitlements says why a repeat has one '
      'effect, and no entry outlives its function', () {
    final found = entryPoints(
      _snapshots(),
      readRights(File('assets/instance/contract.txt').readAsStringSync()),
      _namedByServer(),
    );
    final listed = {for (final p in proofs) p.name};
    expect(
      found.difference(listed).toList()..sort(),
      isEmpty,
      reason: 'send each twice in a pgTAP file and write its proof into test/lint/twice_has_one_effect.txt',
    );
    expect(
      listed.difference(found).toList()..sort(),
      isEmpty,
      reason: 'these are gone, or write none of these tables any more: remove them from the list',
    );
  });

  test('each entry stands once, in order, with a known kind, a sentence, and a test that exists', () {
    final names = [for (final p in proofs) p.name];
    expect(names, names.toSet().toList()..sort());
    for (final p in proofs) {
      expect(_kinds, contains(p.kind), reason: p.name);
      expect(p.sentence.trim(), isNotEmpty, reason: p.name);
      if (p.test != '-') expect(File(p.test).existsSync(), isTrue, reason: '${p.name}: ${p.test}');
    }
  });

  test('a proof by request id is of a function that takes one', () {
    final snapshots = _snapshots();
    for (final p in proofs.where((p) => p.kind == 'request')) {
      // Named once in the head; a second time only where the function uses it.
      final uses = RegExp(r'\bp_[a-z_]*request_id\b').allMatches(_withoutComments(snapshots[p.name] ?? '')).length;
      expect(uses, greaterThan(1), reason: '${p.name} takes no request id, or does not use it');
    }
  });

  test('the functions without a proof only get fewer', () {
    expect(proofs.where((p) => p.kind == 'none'), hasLength(_withoutProof));
  });

  test('a planted function that writes through a helper is found; a reader, a helper and a comment are not', () {
    const snapshots = {
      'sell': 'begin perform public.post_line(p_id); end',
      'post_line': 'begin insert into public.ledger_entries values (1); end',
      'read_it': 'begin -- post_line(p_id) writes, this reads\n return; end',
      'run_tool': "begin execute format('select public.%I()', 'tool_' || p_name); end",
      'tool_book': 'begin update public.reservations set seat_id = null; end',
      'rename': 'begin update public.members set nickname = p_name; end',
      'nightly': 'begin perform public.post_line(p_id); end',
    };
    const person = (roles: {'authenticated', 'service_role'}, trigger: false);
    const server = (roles: {'service_role'}, trigger: false);
    const rights = {
      'sell': person,
      'post_line': server,
      'read_it': person,
      'run_tool': person,
      'tool_book': server,
      'rename': person,
      'nightly': server,
    };
    expect(entryPoints(snapshots, rights, const {}), {'sell', 'run_tool', 'nightly'});
    expect(entryPoints(snapshots, rights, const {'post_line'}), {'sell', 'run_tool', 'nightly', 'post_line'});
  });

  test('the contract is read: who may execute a function, and which one a trigger calls', () {
    final rights = readRights(
      'routine public.a(p_x numeric(10,2)) -> jsonb | function | definer | volatile | exec:authenticated,service_role | body:1\n'
      'routine public.b() -> trigger | function | definer | volatile | exec: | body:2\n',
    );
    expect(rights['a']?.roles, {'authenticated', 'service_role'});
    expect(rights['b']?.trigger, isTrue);
  });
}
