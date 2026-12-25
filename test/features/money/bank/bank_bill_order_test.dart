// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill recorded from a movement charges the order whose number the movement names, when that order is one of the
// supplier paid. The amount stays what the bank paid.
import 'dart:async';

import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankBillProposal;
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../purchase_bill_form_kit.dart';

/// A debit of 793.43 to [payee] with the words [text].
BankBillProposal _debit(String text, {String payee = 'Agence Numa'}) => BankBillProposal(
  lineId: 'bank-1',
  grossCents: 79343,
  day: DateTime(2026, 12, 3),
  description: text,
  text: text,
  counterpartyName: payee,
);

/// Opens the form of a bill from [debit] over the orders [known].
Future<BillPurchases> _open(WidgetTester tester, BankBillProposal debit, List<PurchaseOrder> known) async {
  final purchases = BillPurchases();
  await openNewBill(
    tester,
    purchases: purchases,
    orders: BillOrders(known),
    open: (context) => unawaited(showPurchaseBillDialog(context, 'ws', proposal: debit)),
  );
  return purchases;
}

/// The order picked in the form.
String? _order(WidgetTester tester) =>
    tester.widget<DropdownButton<String?>>(find.descendant(of: billField('purchase-order-link'), matching: find.byType(DropdownButton<String?>))).value;

void main() {
  test('a debit names a document number as a word of its own only', () {
    final debit = _debit('Invoice for po-2026-0004, thank you');
    expect(debit.names('PO-2026-0004'), isTrue);
    expect(debit.names('PO-2026-000'), isFalse, reason: 'the start of a longer number');
    expect(debit.names('thank'), isFalse, reason: 'a word without a digit is no number');
  });

  testWidgets('the order the movement names is picked, and the amount stays that of the movement', (tester) async {
    final purchases = await _open(tester, _debit('PO-2026-0004 net'), [billOrder('PO-2026-0003', [100]), billOrder('PO-2026-0004', [2500])]);
    expect(_order(tester), 'PO-2026-0004');
    await tapBill(tester, 'purchase-save');
    expect((purchases.sent.single.supplierId, purchases.sent.single.grossCents), ('s-1', 79343));
  });

  testWidgets('an unknown payee takes the supplier of the order', (tester) async {
    await _open(tester, _debit('PO-2026-0004', payee: 'NUMA SARL PARIS'), [billOrder('PO-2026-0004', [2500])]);
    expect(_order(tester), 'PO-2026-0004');
  });

  testWidgets('no order is picked when none is named, two are, or it is a draft', (tester) async {
    final orders = [
      billOrder('PO-2026-0003', [100]),
      billOrder('PO-2026-0004', [2500]),
      billOrder('PO-2026-0005', [2500], state: PurchaseOrderState.draft),
    ];
    for (final text in ['NUMA 4711', 'PO-2026-0003 and PO-2026-0004', 'PO-2026-0005']) {
      await tester.pumpWidget(const SizedBox());
      await _open(tester, _debit(text), orders);
      expect(_order(tester), isNull, reason: text);
    }
  });
}
