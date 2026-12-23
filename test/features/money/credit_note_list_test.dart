// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Credit notes in the invoicing home and on the customer's page: their own
// filter, the word in the row, an amount below zero, and "You owe" where the
// business owes the customer; at a phone's, a tablet's and a desk's width.
import 'package:deskilo/features/money/application/customer_statement_of_page.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/presentation/invoicing/customer_page.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _today = DateTime(2026, 12, 22);

Receivable _r(
  String id, {
  required int total,
  required int open,
  required ReceivableStage stage,
  int paid = 0,
  int credited = 0,
}) => Receivable(
  invoiceId: id,
  customerId: 'c-$id',
  customerName: 'Customer $id',
  number: 'INV-$id',
  currency: 'EUR',
  totalMinor: total,
  openMinor: open,
  issuedOn: DateTime(2026, 12, 3),
  dueOn: DateTime(2026, 12, 30),
  stage: stage,
  paidMinor: paid,
  creditedMinor: credited,
);

/// An open invoice, one settled by payment and credit, a credit note taken
/// off its invoice and one to pay back.
final _all = [
  _r('open', total: 30000, open: 30000, stage: ReceivableStage.open),
  _r(
    'settled',
    total: 373680,
    open: 0,
    stage: ReceivableStage.paid,
    paid: 355920,
    credited: 17760,
  ),
  _r('off', total: -17760, open: 0, stage: ReceivableStage.takenOff),
  _r('back', total: -9759, open: 9759, stage: ReceivableStage.refundOwed),
];

Finder _k(String key) => find.byKey(ValueKey(key));

Finder _in(String key, String text) =>
    find.descendant(of: _k(key), matching: find.textContaining(text));

Future<void> _home(WidgetTester tester, double width) async {
  await pumpApp(
    tester,
    Scaffold(
      body: InvoicingHome(
        data: InvoicingHomeData(
          receivables: _all,
          today: _today,
          month: 'December',
          currency: 'EUR',
          mode: ReminderMode.byHand,
        ),
        actions: InvoicingHomeActions(
          onOpenInvoice: (_) {},
          onOpenCustomer: (_) {},
          onCustomerAction: (_, _) {},
          onTodo: (_) {},
          onRetry: (_) {},
          onNewInvoice: () {},
        ),
      ),
    ),
    size: Size(width, 1200),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const [390.0, 768.0]) {
    testWidgets('below the desk at ${width.toInt()} px the filter lists the '
        'credit notes, named and below zero', (tester) async {
      await _home(tester, width);
      await _tap(tester, _k('invoicing-filter-creditNotes'));
      expect(tester.takeException(), isNull);
      expect(_in('invoicing-row-off', 'Credit note'), findsOneWidget);
      expect(_in('invoicing-row-off', '-€177.60'), findsOneWidget);
      expect(_in('invoicing-row-off', 'Taken off the invoice'), findsOneWidget);
      expect(_in('invoicing-row-back', '-€97.59'), findsOneWidget);
      expect(_in('invoicing-row-back', 'due'), findsNothing);
      expect(_k('invoicing-row-settled'), findsNothing);
      expect(find.textContaining('2 credit notes'), findsOneWidget);

      await _tap(tester, _k('invoicing-filter-paid'));
      expect(_k('invoicing-row-off'), findsNothing);
      expect(
        _in('invoicing-row-settled', 'Settled: €3,559.20 paid, €177.60 credited'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('at the desk the chip counts them, the row names them and the '
      'totals are below zero', (tester) async {
    await _home(tester, 1440);
    await _tap(
      tester,
      find.descendant(of: _k('invoicing-view'), matching: find.text('Invoices')),
    );
    expect(find.text('Paid 1'), findsOneWidget);
    await _tap(tester, _k('records-chip-creditNotes'));
    expect(find.text('Credit notes 2'), findsOneWidget);
    expect(_in('records-row-off', 'Credit note'), findsOneWidget);
    expect(_in('records-row-off', '-€177.60'), findsOneWidget);
    // The amount and what is open of it are both to pay back.
    expect(_in('records-row-back', '-€97.59'), findsNWidgets(2));
    expect(
      tester.widget<Text>(_k('records-total-EUR')).data,
      contains('-€97.59'),
      reason: 'what is to be paid back, never an amount to collect',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('from the refund task the customer reads "You owe"', (
    tester,
  ) async {
    for (final width in const [390.0, 1440.0]) {
      await _home(tester, width);
      // Below the desk the to-dos open from the summary.
      if (width < 600) await _tap(tester, _k('invoicing-summary-review'));
      await _tap(tester, _k('invoicing-todo-payOutRefunds'));
      expect(find.text('You owe €97.59'), findsOneWidget, reason: '$width');
      expect(find.text('Customer off'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('the customer\'s page at ${width.toInt()} px says "You owe" '
        'and names the credit note', (tester) async {
      final back = _all.last;
      await pumpApp(
        tester,
        CustomerPage(
          customerId: back.customerId,
          receivables: [back],
          today: _today,
          mode: ReminderMode.byHand,
          statement: customerStatementOfPage(
            customerId: back.customerId,
            asOf: _today,
            receivables: [back],
            unassigned: const [],
            ledgerCurrency: 'EUR',
          ),
          onOpenInvoice: (_) {},
          onAction: (_) {},
        ),
        size: Size(width, 900),
        overrides: standardTestOverrides(),
      );
      await tester.pumpAndSettle();
      expect(_in('customer-page-owed', 'YOU OWE'), findsOneWidget);
      expect(
        tester.widget<Text>(_k('customer-page-owed-EUR')).data,
        '€97.59',
      );
      expect(_in('customer-page-invoice-back', 'Credit note'), findsOneWidget);
      expect(_in('customer-page-invoice-back', '-€97.59'), findsOneWidget);
      expect(_in('customer-page-story', 'Credit note INV-back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
