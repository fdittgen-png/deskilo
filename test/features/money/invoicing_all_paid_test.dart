// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page Invoices when every invoice is paid: it says so and opens the paid ones, at the desk and on a phone. It says
// nothing of the kind while one is open, none is paid, or the list is not read to its end.
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// An invoice of 100.00, paid or still open.
Receivable _invoice(String number, {required bool paid}) => Receivable(
  invoiceId: number,
  customerId: 'c',
  customerName: 'Atelier Nord',
  number: number,
  currency: 'EUR',
  totalMinor: 10000,
  openMinor: paid ? 0 : 10000,
  paidMinor: paid ? 10000 : 0,
  issuedOn: DateTime(2026, 10),
  dueOn: DateTime(2026, 11, 20),
  paidOn: paid ? DateTime(2026, 10, 9) : null,
  stage: paid ? ReceivableStage.paid : ReceivableStage.open,
);

/// Shows the page with [receivables]; [read] is false while the list is not complete.
Future<void> _show(WidgetTester tester, List<Receivable> receivables, {required Size size, bool read = true}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: InvoicingHome(
        data: InvoicingHomeData(
          receivables: receivables,
          today: DateTime(2026, 11, 10),
          month: 'November',
          currency: 'EUR',
          mode: ReminderMode.byHand,
          listRead: read,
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
    size: size,
  );
  await tester.pumpAndSettle();
}

void main() {
  const says = 'Every invoice is paid.';
  final button = find.text('Show the paid invoices');
  for (final (where, size) in const [('at the desk', Size(1400, 1200)), ('on a phone', Size(390, 2400))]) {
    testWidgets('$where: every invoice paid is said, and the button shows the paid ones', (tester) async {
      await _show(tester, [_invoice('2026-0001', paid: true)], size: size);
      expect(find.text(says), findsOneWidget);
      expect(find.textContaining('2026-0001'), findsNothing);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text(says), findsNothing);
      expect(find.textContaining('2026-0001'), findsWidgets);
    });

    testWidgets('$where: not said while one is open, none is paid, or the list is not complete', (tester) async {
      final paid = _invoice('2026-0001', paid: true);
      await _show(tester, [paid, _invoice('2026-0002', paid: false)], size: size);
      expect(find.text(says), findsNothing);
      await _show(tester, const [], size: size);
      expect(find.text(says), findsNothing);
      await _show(tester, [paid], size: size, read: false);
      expect(find.text(says), findsNothing);
    });
  }
}
