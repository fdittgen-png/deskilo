// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Me › Finances says in words: how much is late in each currency and never a sum of two, and what the day beside a
// document is.
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/my_finances_screen.dart' show invoice, show, showSums;

/// The line that says what is late.
Text _late(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('finances-overdue')));

void main() {
  testWidgets('what is late is said for each currency, once the amounts are shown', (tester) async {
    await show(
      tester,
      FinanceOverview(
        invoices: [
          invoice('a', due: DateTime(2020)),
          invoice('b', due: DateTime(2020), state: FinanceState.partiallyPaid, total: 5000, paid: 2000),
          invoice('c', ws: 'London', currency: 'GBP', due: DateTime(2020), total: 7000),
          invoice('fine', due: DateTime(2099), total: 90000),
        ],
      ),
    );
    expect(_late(tester).data, '3 overdue · EUR •••• · GBP ••••', reason: 'hidden as the sums above it are');
    expect(_late(tester).semanticsLabel, '3 overdue, amounts hidden');
    await showSums(tester);
    expect(_late(tester).data, '3 overdue · €130.00 · £70.00');
  });

  testWidgets('nothing is late: nothing is said', (tester) async {
    await show(tester, FinanceOverview(invoices: [invoice('fine', due: DateTime(2099))]));
    expect(find.byKey(const ValueKey('finances-overdue')), findsNothing);
  });

  testWidgets('a document without a due day says that the day is the one it was issued on', (tester) async {
    await show(tester, FinanceOverview(invoices: [invoice('bare'), invoice('due', due: DateTime(2099))]));
    expect(find.textContaining(RegExp(r'Issued on [A-Z][a-z]{2} \d+, 2026')), findsOneWidget);
    expect(find.textContaining('Due Jan 1, 2099'), findsOneWidget);
  });
}
