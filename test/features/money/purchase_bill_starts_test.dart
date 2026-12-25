// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new bill starts at: the due day after its date, a business without VAT, and the line of a bank statement.
import 'dart:async';

import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankBillProposal;
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';

void main() {
  testWidgets('the due day follows the date of the bill until a person types one', (tester) async {
    final purchases = BillPurchases();
    await openNewBill(tester, purchases: purchases);
    await pickBill(tester, 'purchase-supplier', 'Agence Numa');
    await tester.pumpAndSettle();
    await typeBill(tester, 'purchase-gross', '120.00');
    expect(find.text('1/22/2027'), findsOneWidget);
    await dateBill(tester, 'purchase-invoice-date', '12/01/2026');
    expect(find.text('12/31/2026'), findsOneWidget);
    await dateBill(tester, 'purchase-due-date', '01/15/2027');
    await dateBill(tester, 'purchase-invoice-date', '12/02/2026');
    await tapBill(tester, 'purchase-save');
    final sent = purchases.sent.single;
    expect((sent.originalDate, sent.dueOn), (DateTime(2026, 12, 2), DateTime(2027, 1, 15)));
  });

  testWidgets('a business without VAT is asked for no rate and no share, and its bill has no VAT', (tester) async {
    final purchases = BillPurchases();
    await openNewBill(tester, purchases: purchases, overrides: [businessChargesVatProvider.overrideWithValue(false)]);
    await typeBill(tester, 'purchase-gross', '120.00');
    await tapBill(tester, 'purchase-line-more');
    for (final key in ['purchase-vat', 'purchase-vat-line', 'purchase-tax', 'purchase-share']) {
      expect(billField(key), findsNothing, reason: key);
    }
    expect(find.textContaining('VAT'), findsNothing);
    await tapBill(tester, 'purchase-save');
    final line = purchases.sent.single.lines.single;
    expect((line.grossCents, line.taxRatePercent, line.taxCents), (12000, 0, 0));
  });

  testWidgets('a bill from a bank line takes its amount, day, words and supplier, and names the line', (tester) async {
    final purchases = BillPurchases();
    await openNewBill(
      tester,
      purchases: purchases,
      open: (context) => unawaited(
        showPurchaseBillDialog(
          context,
          'ws',
          proposal: BankBillProposal(
            lineId: 'bank-1',
            grossCents: 12000,
            day: DateTime(2026, 12, 3),
            description: 'NUMA 4711',
            counterpartyName: 'Agence Numa',
          ),
        ),
      ),
    );
    await tapBill(tester, 'purchase-bill-same-date'); // the person states that the bill has the day of the debit
    await tapBill(tester, 'purchase-save');
    final sent = purchases.sent.single;
    expect((sent.sourceBankLineId, sent.supplierId, sent.reference), ('bank-1', 's-1', ''));
    expect((sent.originalDate, sent.dueOn), (DateTime(2026, 12, 3), DateTime(2027, 1, 2)));
    final line = sent.lines.single;
    expect((line.description, line.grossCents, line.taxRatePercent, line.taxCents), ('NUMA 4711', 12000, 20, 2000));
  });
}
