// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The history on a customer's page: one line with its day for each invoice, payment, part payment, credit note and
// reminder, in the order of the days; what could not be read is said, and nothing is made up in its place.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/customer_history.dart';
import 'package:deskilo/features/money/application/payment_candidates.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/invoice_steps.dart';
import 'package:deskilo/features/money/presentation/invoicing/customer_page.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A document of the customer, issued on [issued].
Receivable _doc(String number, DateTime issued, {ReceivableStage stage = ReceivableStage.open, DateTime? paidOn, int reminders = 0}) =>
    Receivable(
      invoiceId: number,
      customerId: 'c',
      customerName: 'Atelier Nord',
      number: number,
      currency: 'EUR',
      totalMinor: 12000,
      openMinor: stage == ReceivableStage.paid ? 0 : 7000,
      issuedOn: issued,
      dueOn: issued.add(const Duration(days: 14)),
      stage: stage,
      paidOn: paidOn,
      remindersSent: reminders,
    );

/// A payment of which [left] is assigned to no invoice.
PaymentLeft _free(DateTime on, int left, {LedgerCategory category = LedgerCategory.payment}) => PaymentLeft(
  entry: LedgerEntry(
    id: 'free-${category.name}',
    memberId: 'c',
    kind: LedgerKind.credit,
    category: category,
    amountCents: left,
    description: '',
    period: '2026-11',
    createdAt: on,
  ),
  receivedCents: left,
  assignedCents: 0,
  leftCents: left,
);

final _mine = [
  _doc('F-2', DateTime(2026, 10, 5), reminders: 2),
  _doc('F-1', DateTime(2026, 8, 5), stage: ReceivableStage.paid, paidOn: DateTime(2026, 9, 2)),
  _doc('A-1', DateTime(2026, 10, 20), stage: ReceivableStage.takenOff),
];

final _steps = InvoiceSteps(
  payments: {
    'F-1': [TaxPointPayment(DateTime(2026, 9, 2), 9000), TaxPointPayment(DateTime(2026, 8, 25), 3000)],
    'F-2': [TaxPointPayment(DateTime(2026, 11, 3), 3000)],
  },
  reminders: {
    'F-2': [DateTime(2026, 10, 25), DateTime(2026, 11, 5)],
  },
);

/// The lines of the history as the page shows them, each with its day.
List<String> _lines(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: find.byKey(const ValueKey('customer-page-story')), matching: find.byType(Text)),
  ))
    if ((t.data ?? '').isNotEmpty) t.data!,
];

void main() {
  /// Shows the page with [steps].
  Future<void> show(WidgetTester tester, InvoiceSteps? steps) async {
    await pumpApp(
      tester,
      CustomerPage(
        customerId: 'c',
        receivables: _mine,
        today: DateTime(2026, 11, 10),
        mode: ReminderMode.byHand,
        steps: steps,
        payments: [_free(DateTime(2026, 11, 8), 1000)],
        ledgerCurrency: 'EUR',
        onOpenInvoice: (_) {},
        onAction: (_) {},
      ),
      size: const Size(600, 3000),
      overrides: standardTestOverrides(),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('one line with its day for each invoice, payment, credit note and reminder, in order', (tester) async {
    await show(tester, _steps);
    expect(_lines(tester).take(18), [
      'Invoice F-1 issued', 'Aug 5',
      'Payment of €30.00 for invoice F-1', 'Aug 25',
      'Payment of €90.00: invoice F-1 is now paid', 'Sep 2',
      'Invoice F-2 issued', 'Oct 5',
      contains('A-1'), 'Oct 20',
      'Reminder 1 for invoice F-2', 'Oct 25',
      'Payment of €30.00 for invoice F-2', 'Nov 3',
      'Reminder 2 for invoice F-2', 'Nov 5',
      'Payment of €10.00, not assigned to an invoice yet', 'Nov 8',
    ]);
  });

  testWidgets('not read, it says what the invoices say and gives no day to a reminder', (tester) async {
    await show(tester, null);
    final lines = _lines(tester);
    expect(lines, containsAllInOrder(['Invoice F-1 issued', 'Aug 5', 'Invoice F-1 paid', 'Sep 2']));
    expect(lines[lines.indexOf('2 reminders shared for F-2') + 1], isNot(matches(RegExp(r'^[A-Z][a-z]{2} \d'))));
    expect(lines.where((t) => t.startsWith('Payment of €30.00')), isEmpty);
  });

  test('on one day an invoice is issued before it is reminded of or paid', () {
    final day = DateTime(2026, 10, 5);
    final steps = customerStepsOf(
      [_doc('F-9', day.add(const Duration(hours: 18)), stage: ReceivableStage.paid, paidOn: day)],
      steps: InvoiceSteps(
        payments: {'F-9': [TaxPointPayment(day, 12000)]},
        reminders: {'F-9': [day.add(const Duration(hours: 9))]},
      ),
    );
    expect([for (final s in steps) s.kind], [
      CustomerStepKind.issued,
      CustomerStepKind.reminder,
      CustomerStepKind.paymentLast,
    ]);
  });

  test('a credit kept on the account is no payment of the history', () {
    final steps = customerStepsOf(
      const [],
      steps: const InvoiceSteps(),
      free: [_free(DateTime(2026, 11, 8), 500, category: LedgerCategory.adjustment)],
    );
    expect(steps, isEmpty);
  });

  test('the demo tells the payments that count and the reminders of this member, and of no one else', () async {
    Invoice invoice(String id, String member) => Invoice(
      id: id,
      workspaceId: 'w',
      memberId: member,
      number: id,
      issuedAt: DateTime(2026, 10),
      title: id,
      lines: const [],
      totalCents: 12000,
      currency: 'EUR',
      memberName: member,
      memberAddress: '',
      workspaceName: 'W',
      workspaceAddress: '',
      issuerName: 'O',
      signature: '',
    );
    InvoiceMatch part(String id, int cents, {bool waits = false}) => InvoiceMatch(
      invoiceId: id,
      paidCents: cents,
      resolution: 'under_accepted',
      status: (waits ? MatchStatus.pending : MatchStatus.confirmed).wire,
      matchedAt: DateTime(2026, 11, 3),
      byName: 'O',
    );
    final money = DemoMoney();
    money.invoices.addAll([invoice('mine', 'c'), invoice('whole', 'c'), invoice('other', 'd')]);
    money.invoiceMatchesStore.addAll({'mine': part('mine', 3000), 'whole': part('whole', 12000), 'other': part('other', 500)});
    money.invoiceMatchPaymentsStore['mine'] = [part('mine', 3000), part('mine', 900, waits: true)];
    money.invoiceReminders.addAll({
      'mine': [DateTime(2026, 11, 2), DateTime(2026, 11)],
      'other': [DateTime(2026, 11)],
    });
    final read = await money.invoiceQueries.fetchInvoiceSteps(workspaceId: 'w', customerId: 'c');
    expect({for (final e in read.payments.entries) e.key: [for (final p in e.value) p.cents]}, {
      'mine': [3000],
      'whole': [12000],
    });
    expect(read.reminders, {
      'mine': [DateTime(2026, 11), DateTime(2026, 11, 2)],
    });
  });
}
