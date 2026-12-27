// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4860 — the Demo's month close says what each document is, and every count
// has one definition, through the real routed app at the desk (1440 x 900):
//   * each newcomer charge is a tariff the space holds, at its price: Farid's
//     pack is the package /billing lists, Studio Nord's half days are the
//     meeting room's half-day price;
//   * /invoices says the month's invoice and its credit note apart, never one
//     netted "credit";
//   * the wizard's "Reminders due" counts exactly the reminders "Share
//     reminders by hand" lists.
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/screens/demo_journeys.dart' show pumpDemo;
import '../helpers/screens/invoices.dart' show openInvoicingTodo;

/// Bounded pumps: a page that never settles fails on what it shows.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _go(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
  await _settle(tester);
}

/// The texts under the widget keyed [key].
List<String> _texts(String key) => [
  for (final e in find
      .descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text))
      .evaluate())
    (e.widget as Text).data ?? '',
];

void main() {
  testWidgets('the newcomers are charged at the tariffs the space lists',
      (tester) async {
    final journey = await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    final f = journey.fixture;
    final room = f.floorPlan.offices.singleWhere((o) => o.id == DemoSpace.meetingRoom);
    final charges = f.money.ledger.where(
      (e) =>
          {demoStudioNord, demoFaridHaddad}.contains(e.memberId) &&
          e.kind == LedgerKind.charge,
    );
    expect(charges, hasLength(3));
    for (final c in charges) {
      if (c.category == LedgerCategory.package) {
        expect(
          f.money.packages.where((p) => p.active && p.name == c.description && p.priceCents == c.amountCents),
          hasLength(1),
          reason: '${c.description}: a package /billing lists, at its price',
        );
      } else {
        expect((c.description, c.amountCents), ('${room.name}, half day', room.priceCents));
      }
    }
    expect(room.priceCents, demoMeetingRoomHalfDayCents);
    await _go(tester, '/billing');
    expect(find.text(demoReleasedPack.name), findsWidgets, reason: 'the pack is on /billing');
  });

  testWidgets('whoever left last month stands in the month to invoice, with until when they were a member', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    await _go(tester, '/invoices');
    await openInvoicingTodo(tester);
    await tester.tap(find.byKey(const ValueKey('invoicing-todo-invoiceTheMonth')));
    await _settle(tester);
    expect(
      _texts('invoice-month-line-$demoIrisMoreau').join(' '),
      allOf(contains('Iris Moreau'), contains('Was a member until')),
    );
    expect(find.byKey(const ValueKey('invoice-month-fix-$demoIrisMoreau')), findsNothing, reason: 'her address is on file');
  });

  testWidgets('/invoices says the month\'s invoice and its credit note apart, '
      'and the wizard counts the reminders the queue lists', (tester) async {
    final f = (await pumpDemo(tester, openHub: false, size: const Size(1440, 900))).fixture;
    // the half plan of the year the Demo is opened in
    final fee = f.money.feeBands.singleWhere((b) => b.fromPct < 50 && 50 <= b.toPct).feeCents;
    await _go(tester, '/invoices');
    await openInvoicingTodo(tester);
    final todo = _texts('invoicing-todo');
    expect(
      todo,
      contains('3 customers · 2 invoices €${((8000 + fee) / 100).toStringAsFixed(2)} · 1 credit note €40.00'),
      reason: 'the invoices of Studio Nord (€80) and of Iris, who left and owes the half plan of last month, and Farid\'s credit note, each for what it is',
    );
    expect(todo.where((t) => t.contains('credit €')), isEmpty, reason: 'nothing is netted into one credit');
    final share = todo.indexOf('Share reminders by hand');
    expect(share, isNot(-1));
    final listed = int.parse(RegExp(r'^(\d+) invoices').firstMatch(todo[share + 1])!.group(1)!);

    await _go(tester, '/invoicing/wizard');
    final due = _texts('wizard-review-overdue');
    expect(due, contains('Reminders due'));
    expect(
      int.parse(due.first),
      listed,
      reason: 'one definition: the reminders due are the queue "Share reminders by hand" lists',
    );
    expect(listed, 3);
  });
}
