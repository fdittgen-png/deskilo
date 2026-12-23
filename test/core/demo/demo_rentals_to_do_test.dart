// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo shows what a rental becomes: its customer waits under To do of the invoicing page with the rentals that are over,
// one tap opens their invoice and one more issues it; voiding that invoice brings the customer back.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;
import '../../helpers/screens/invoices.dart' show openInvoicingTodo;

/// The page keeps drawing, so a settle would not end: enough frames for its reads and transitions.
Future<void> _pumps(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Taps the control [key] once it is on the screen.
Future<void> _tap(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  await tester.ensureVisible(control);
  await _pumps(tester);
  await tester.tap(control);
  await _pumps(tester);
}

/// Opens the invoicing page's "To do".
Future<void> _toDo(WidgetTester tester) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/invoices');
  await _pumps(tester);
  await openInvoicingTodo(tester);
}

void main() {
  testWidgets('from To do to the issued invoice in two taps, and back to To do when it is voided', (tester) async {
    final f = (await pumpDemo(tester, openHub: false, size: const Size(1440, 1400))).fixture;
    final entry = find.byKey(const ValueKey('customer-rentals-demo-customer-lumi'), skipOffstage: false);
    final before = {for (final i in f.money.invoices) i.id};
    await _toDo(tester);
    await _tap(tester, 'customer-rentals-invoice-demo-customer-lumi');
    await _tap(tester, 'standalone-issue');
    final issued = f.money.invoices.singleWhere((i) => !before.contains(i.id));
    expect((issued.memberId, issued.lines.length, issued.totalCents), ('demo-customer-lumi', 2, 2400));

    await _toDo(tester);
    expect(entry, findsNothing, reason: 'the rentals are on the invoice');

    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.invoice(issued.id));
    await _pumps(tester);
    await _tap(tester, 'invoice-page-more');
    await _tap(tester, 'invoice-more-cancel');
    await _tap(tester, 'invoice-void-confirm');
    expect(f.money.invoices.singleWhere((i) => i.id == issued.id).isVoided, isTrue);
    await _toDo(tester);
    expect(entry, findsOneWidget, reason: 'a voided invoice bills nothing');
  });

  testWidgets("the Demo's customer has rentals to invoice, those still to come left out", (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    await _toDo(tester);
    final entry = find.byKey(const ValueKey('customer-rentals-demo-customer-lumi'), skipOffstage: false);
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.textContaining(AppLocalizationsEn().rentalsDueCount(2)), skipOffstage: false),
      findsOneWidget,
    );
  });
}
