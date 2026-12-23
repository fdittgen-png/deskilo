// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo shows what a rental becomes: its customer waits under To do of the invoicing page with the rentals that are over.
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;
import '../../helpers/screens/invoices.dart' show openInvoicingTodo;

void main() {
  testWidgets("the Demo's customer has rentals to invoice, those still to come left out", (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/invoices');
    // the page keeps drawing: a settle would not end
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await openInvoicingTodo(tester);
    final entry = find.byKey(const ValueKey('customer-rentals-demo-customer-lumi'), skipOffstage: false);
    expect(entry, findsOneWidget);
    expect(
      find.descendant(of: entry, matching: find.textContaining(AppLocalizationsEn().rentalsDueCount(2)), skipOffstage: false),
      findsOneWidget,
    );
  });
}
