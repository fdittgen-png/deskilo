// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a supplier's bill: one title, one state with its next step, one way out, on a phone and on a desk.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/purchase_order_stock_seam.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_detail_view.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

/// What the state line of the page says.
String _state(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: billField('purchase-state'), matching: find.byType(Text)).first).data!;

/// The page of the bill 'bill-1' over [purchases], for a person who holds the rights [held].
Future<void> _pump(WidgetTester tester, NotePurchases purchases, {
  Size size = const Size(1440, 900),
  Set<String> held = const {},
  BillOrders? orders,
  List<Override> overrides = const [],
}) =>
    pumpBill(
      tester,
      PurchaseRecord(workspaceId: 'ws', purchaseId: 'bill-1', held: held),
      purchases: purchases,
      orders: orders ?? noteOrders(),
      size: size,
      overrides: overrides,
    );

/// A stock that shows its block for whatever document it is asked about.
class _Goods extends Fake implements PurchaseOrderStockSeam {
  @override
  Widget? goodsOfDocument(BuildContext context, WidgetRef ref, {required String workspaceId, required String kind, required String id}) =>
      const Text('goods', key: ValueKey('goods'));
}

void main() {
  const all = {'managePurchases', 'approveExpenses', 'recordOutgoingPayments'};
  const rule = CreditNoteRule(decides: false);
  const title = 'Supplier bill F-bill-1 · Agence Numa';

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} px a held bill says why and offers both ways out under one title', (tester) async {
      await _pump(tester, NotePurchases([noteBill('bill-1', rule: rule)]), size: size, held: all);
      // the bar of a phone has room for the number; the supplier then stands in the page
      expect(find.text(size.width < 600 ? 'Supplier bill F-bill-1' : title), findsOneWidget);
      expect(find.textContaining('Agence Numa'), findsWidgets);
      expect(find.text('Purchases'), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing, reason: 'the page has its way back, not a second close');
      expect(_state(tester), allOf(startsWith('On hold'), contains('695.84')));
      expect(find.textContaining('Release and owe'), findsOneWidget);
      expect(billField('purchase-claim-credit-owed-bill-1'), findsOneWidget);
      expect(
        tester.getTopLeft(billField('purchase-claim-release-owed-bill-1')).dy,
        lessThan(tester.getTopLeft(find.text('Lines')).dy),
        reason: 'the way out stands with the state, not at the foot',
      );
      expect(billField('purchase-chip-settlement'), findsNothing);
      expect(billField('purchase-claim-owed-bill-1'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('releasing says that the whole amount is then owed', (tester) async {
    await _pump(tester, NotePurchases([noteBill('bill-1')]), held: all);
    await tapBill(tester, 'purchase-claim-release-owed-bill-1');
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('793.43')), findsOneWidget);
  });

  testWidgets('a bill to pay says what is left and leads to the payment; who may not pay is offered none', (tester) async {
    final open = [noteBill('bill-1', state: ObligationState.open, left: 40000)];
    await _pump(tester, NotePurchases(open), held: all);
    expect(_state(tester), allOf(startsWith('To pay'), contains('400.00 left')));
    await tapBill(tester, 'purchase-claim-pay-owed-bill-1');
    expect(find.byType(AlertDialog), findsOneWidget);
    await _pump(tester, NotePurchases(open), held: const {'managePurchases'});
    expect(billField('purchase-claim-pay-owed-bill-1'), findsNothing);
  });

  testWidgets('a paid bill says so and offers no step', (tester) async {
    await _pump(tester, NotePurchases([noteBill('bill-1', state: ObligationState.open, left: 0)]), held: all);
    expect(_state(tester), startsWith('Paid'));
    expect(billField('purchase-claim-pay-owed-bill-1'), findsNothing);
  });

  testWidgets('goods put away stand only on a bill with an order or a stock item', (tester) async {
    final seam = [purchaseOrderStockSeamProvider.overrideWithValue(_Goods())];
    await _pump(tester, NotePurchases([noteBill('bill-1')]), overrides: seam);
    expect(billField('goods'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    const cleaning = PurchaseLine(lineNo: 1, description: 'Cleaning', grossCents: 79343, recognitionKind: 'operating');
    await _pump(tester, NotePurchases([noteBill('bill-1', lines: const [cleaning])]), orders: BillOrders(const []), overrides: seam);
    expect(billField('goods'), findsNothing);
  });

  testWidgets('opened over the list on a phone it covers it: one title and one close button', (tester) async {
    await pumpBill(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open-list'),
          onPressed: () => showPurchasesSheet(context, 'ws', canCapture: true, toPay: true),
          child: const Text('open'),
        ),
      ),
      purchases: NotePurchases([noteBill('bill-1')]),
      orders: noteOrders(),
      size: const Size(390, 844),
    );
    await tapBill(tester, 'open-list');
    await tapBill(tester, 'payable-owed-bill-1');
    expect(find.descendant(of: find.byType(PurchaseDetailView), matching: find.text(title)), findsOneWidget);
    expect(billField('sheet-close').hitTestable(), findsOneWidget);
    expect(find.text('Purchases').hitTestable(), findsNothing);
    expect(tester.getTopLeft(find.byType(BottomSheet).last).dy, 0);
  });
}
