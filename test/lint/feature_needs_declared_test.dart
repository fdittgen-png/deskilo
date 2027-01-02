// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server function that asks for two functions of the app says that the one needs the other, unless it has a reason to ask
// for both: then the switch a person sees must say so too, or the refusal comes at the moment of use, from a switch nobody
// mentioned. This reads every server function as the database has it and fails on one that asks for two functions of the
// registry of which none stands above the other over parents and needs, unless the list below says why it asks for both.
//
// What it does not see: a second function asked for by another server function that the first one calls.
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The server functions that ask for two functions of which none needs the other, each with why that is no need.
const Map<String, String> _asksForBoth = {
  // one part of the answer or of the work belongs to the second function, the rest works without it
  'admin_create_reservation_for':
      'booking for somebody else, and moving between levels, are two parts of booking a place',
  'business_first_run': 'each number asks for the function of its own job; without one it is nought',
  'calendar_items': 'each kind of entry of the calendar is shown with its own function',
  'counter_goods_taken_back_v1': 'receipts are written without the stock; then no goods come back and the answer is empty',
  'create_invoice': 'taxes, the check of a VAT number and the series of numbers are parts of an invoice',
  'remote_order_placed':
      'an order from another server is taken only with sales orders; without them the connection still sends the own orders',
  'project_work_v1':
      'members recording their own time and milestones are two parts of a project; a business alone has milestones too',
  'create_replenishment_draft_v1': 'the days a supplier needs are read from the contacts when there are any',
  'create_service_v1': 'an article made from an order belongs to both; the articles alone need no orders',
  'einvoice_inbox_rights': 'what is sent and what is received are two rights in one answer',
  'forward_message': 'where a message comes from decides which of the three is asked',
  'has_permission_raw': 'own roles and invoicing by an administrator are two ways to a right',
  'kpi_costs_summary': 'the equipment and the rented rooms are parts of the costs, left out while they are off',
  'kpi_customer_quality': 'the reminders are one part of the figure',
  'kpi_sales_quality': 'the rented rooms are one part of the figure',
  'kpi_vendor_quality': 'the deliveries are one part of the figure',
  'lease_places_standing': 'the classes and the bookings are two parts of what stands on a place, each left out while its function is off',
  'member_permission_raw': 'own roles and invoicing by an administrator are two ways to a right',
  'member_statement': 'extras and agreed prices are two parts of a statement',
  'my_businesses_v1': 'each way in that Me offers asks for the function of its own page; the look of a business is a part of its own',
  'my_businesses_summary_v1': 'the classes of today are one line of the summary',
  'organisation_overview_v1': 'the state and the figures of a house are two parts of the overview',
  'public_availability_read': 'a public page also shows classes, and asks for places only when a place is asked for',
  'purchase_decision_state_v1': 'the link to the settings is one part of the answer',
  'save_purchase_draft_v1': 'another currency and the line of a bank are asked for only when the purchase has one',
  'session_business_cancel_offer_v1': 'what is paid back is one part of the offer',
  'session_cancel_for_business_v1': 'the credit note is asked for only when something was paid',
  'set_booking_rule': 'the rules and the hours are two groups of settings',
  'standalone_invoice_issue_core': 'taxes and the check of a VAT number are parts of an invoice',
  'stock_return_v1': 'a taking out is asked for only when one is brought back',
  'submit_purchase_v1': 'the tax to claim back is one part of a purchase',
  'billing_business_run': 'memberships and use are billed by two functions under the invoices',
  'who_can_access_me': 'the pay and the client records are two lines of the answer, each left out while its function is off',
  'workspace_readiness': 'the assistants are one part of the list',
  // either of them is enough, or what is asked for decides which one
  'accept_commitment_variance_v1':
      'a purchase meets a lease, a rented room or a recurring cost: one of the three is enough',
  'bank_statement_lines_v1':
      'an expected payment is of a lease, a rented room or a recurring cost: one of the three is enough',
  'bi_export_snapshot_v1': 'the kind of file decides which one is asked',
  'counter_till_drawer_transport_set_v1': 'the drawer hangs on the printer or on the terminal',
  'counter_till_save_v3': 'the drawer hangs on the printer or on the terminal',
  'interworkspace_pair':
      'the seller is asked for its sales orders and quotes, the buyer for its purchase orders: no business needs both',
  'interworkspace_rights':
      'selling, buying and adding an item are three rights in one answer, each with its own functions',
  'match_purchase_commitments_v1':
      'a purchase meets a lease, a rented room or a recurring cost: one of the three is enough',
  'order_line_price_v1': 'a price is asked for by an order, a quote or an invoice: one of the three is enough',
  'period_check_exports': 'either way the books leave the app',
  'propose_counterpart_v1': 'the kind of document decides: a quote needs the sales orders, a purchase order does not',
  'record_book_export_v1': 'either way the books leave the app',
  'resource_kind_enabled': 'the kind of place decides which one is asked',
  'save_business_mail_sender_v1': 'the address is used by orders, reminders and invoices: one of the three is enough',
  'set_accounting_credentials': 'the service that is connected decides which one is asked',
  'setup_numbering_plan': 'the series that is asked for decides which one is asked',
  'supplier_guard': 'a supplier belongs to the expenses or to the purchases',
  'session_pass_endings_queue': 'a notice about a pass needs passes and notices; each works without the other',
  // the second one is needed for this work, but the first does other work without it: a need would switch that off
  'change_business_contract_v1': 'recurring costs work without purchases, only their contracts do not',
  'save_business_contract_v1': 'recurring costs work without purchases, only their contracts do not',
  'create_series': 'the app offers no repeat while places are not booked; a series of before stays and can be cancelled',
  'lease_actor': 'the figures, the calendar and the bank go on reading a lease while the expenses are off',
  'sell_credit': 'half-days already bought stay on the account while places are not booked',
  'session_room_hire_on':
      'a class still reserves its room without invoices; the price and the billing of the room wait for them',
};

final _comment = RegExp(r'--[^\n]*');
final _asks = RegExp(r'\b(?:feature_effective|feature_effective_in|require_feature)\s*\(');
final _text = RegExp(r"'(\w+)'");

/// Everything that has to be on for [feature], over parents and needs, without itself unless it stands in a circle.
Set<String> _above(String feature) {
  final found = <String>{};
  final open = [feature];
  while (open.isNotEmpty) {
    final entry = _byKey[open.removeLast()]!;
    for (final above in [?entry.requires, ...entry.alsoNeeds]) {
      if (found.add(above.dbKey)) open.add(above.dbKey);
    }
  }
  return found;
}

final _byKey = {for (final entry in featureManifest.values) entry.feature.dbKey: entry};

/// The functions of the app that the server function [sql] asks for: the names in the calls of the three gates.
Set<String> askedFor(String sql) {
  final source = sql.replaceAll(_comment, '');
  final keys = <String>{};
  for (final call in _asks.allMatches(source)) {
    var end = call.end;
    for (var depth = 1; depth > 0 && end < source.length; end++) {
      if (source[end] == '(') depth++;
      if (source[end] == ')') depth--;
    }
    keys.addAll([
      for (final name in _text.allMatches(source.substring(call.end, end)))
        if (_byKey.containsKey(name.group(1))) name.group(1)!,
    ]);
  }
  return keys;
}

/// The pairs of [keys] that no need explains: neither stands above the other, and no third one of [keys] needs both.
List<String> undeclaredPairs(Set<String> keys) {
  final above = {for (final key in keys) key: _above(key)};
  final list = keys.toList();
  return [
    for (final (i, a) in list.indexed)
      for (final b in list.skip(i + 1))
        if (!above[a]!.contains(b) &&
            !above[b]!.contains(a) &&
            !above.values.any((needed) => needed.contains(a) && needed.contains(b)))
          '$a and $b',
  ];
}

void main() {
  final sources = {
    for (final f in sqlFiles('supabase/schema/functions'))
      f.uri.pathSegments.last.replaceAll('.sql', ''): f.readAsStringSync(),
  };

  test('a server function that asks for two functions says which one needs the other', () {
    expect(sources, isNotEmpty);
    final undeclared = [
      for (final MapEntry(key: name, value: sql) in sources.entries)
        if (undeclaredPairs(askedFor(sql)) case final pairs when pairs.isNotEmpty && !_asksForBoth.containsKey(name))
          '$name: ${pairs.join(', ')}',
    ];
    expect(
      undeclared,
      isEmpty,
      reason:
          'name the need in alsoNeeds of the function\'s entry (and in a migration, with what happens to the '
          'businesses of today), or say in _asksForBoth why the one works without the other:\n${undeclared.join('\n')}',
    );
  });

  test('the list names only server functions that still ask for both', () {
    expect([
      for (final name in _asksForBoth.keys)
        if (undeclaredPairs(askedFor(sources[name] ?? '')).isEmpty) name,
    ], isEmpty);
  });

  test('it finds a function made for it, and not one whose need is declared', () {
    String gate(String a, String b) =>
        "if not public.feature_effective(p_workspace_id, '$a') then return; end if;\n"
        "-- feature_effective(p_workspace_id, 'chat')\n"
        "perform public.require_feature((v_row ->> 'id')::uuid, '$b');";
    expect(undeclaredPairs(askedFor(gate('sessionPasses', 'stockManagement'))), ['sessionPasses and stockManagement']);
    expect(undeclaredPairs(askedFor(gate('sessionPasses', 'standaloneInvoicing'))), isEmpty, reason: 'a need');
    expect(undeclaredPairs(askedFor(gate('sessionPasses', 'moneyTab'))), isEmpty, reason: 'above the parent');
    expect(
      undeclaredPairs({'purchases', 'stockManagement', 'stockReceiving'}),
      isEmpty,
      reason: 'the third needs both',
    );
  });

  test('no function waits for itself over parents and needs, and none needs what already stands above its parent', () {
    expect([
      for (final key in _byKey.keys)
        if (_above(key).contains(key)) key,
    ], isEmpty);
    expect([
      for (final MapEntry(:key, value: entry) in _byKey.entries)
        if (entry.requires case final parent?)
          for (final need in entry.alsoNeeds)
            if (need == parent || _above(parent.dbKey).contains(need.dbKey)) '$key: ${need.dbKey}',
    ], isEmpty);
  });
}
