// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A draft bill is opened again: the form holds everything it says, and saves it over its revision.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_date_missing.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_decision_bar.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_bill_form_kit.dart';

/// The draft these tests open: two lines, one with a printed VAT, half of the other deductible.
PurchaseBillDraft _draft({DateTime? date}) => PurchaseBillDraft.withLines(
  supplierId: 's-1',
  reference: 'F-7',
  originalDate: date,
  dueOn: DateTime(2027, 2, 3),
  lines: [
    PurchaseLineDraft.atRate(grossCents: 266400, percent: 20, deductiblePct: 100, description: 'Desks', recognitionKind: 'asset')
        .withPrintedTax(44401, deductiblePct: 100),
    PurchaseLineDraft.atRate(grossCents: 11000, percent: 10, deductiblePct: 50, description: 'Meal', recognitionKind: 'operating')
        .charging(quantity: 3, unit: 'pcs'),
  ],
);

/// The page's buttons of the draft 'id', read as the page reads it.
class _Page extends ConsumerWidget {
  const _Page(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bill = ref.watch(purchaseDetailProvider((workspaceId: 'ws', purchaseId: id))).value;
    if (bill == null) return const SizedBox.shrink();
    return PurchaseDecisionBar(workspaceId: 'ws', detail: bill, canCapture: true, canDecide: false);
  }
}

/// Saves [draft] and shows its page; answers the purchases and the id.
Future<(BillPurchases, String)> _page(WidgetTester tester, PurchaseBillDraft draft, {BillOrders? orders, Size size = const Size(1440, 900), double scale = 1}) async {
  final purchases = BillPurchases();
  final id = await purchases.saveDraft('ws', 'first', draft);
  purchases.sent.clear();
  await pumpBill(tester, _Page(id), purchases: purchases, orders: orders, size: size, scale: scale);
  return (purchases, id);
}

void main() {
  for (final (size, scale) in const [(Size(1440, 900), 1.0), (Size(390, 844), 1.0), (Size(390, 844), 2.0)]) {
    testWidgets('at ${size.width.toInt()} px, text $scale: opened and saved, the draft says what it said', (tester) async {
      final orders = BillOrders([billOrder('o-1', [1000])], linked: 'o-1');
      final (purchases, id) = await _page(tester, _draft(date: DateTime(2026, 12, 5)), orders: orders, size: size, scale: scale);
      final before = await purchases.fetchDetail('ws', id);
      await tapBill(tester, 'purchase-edit');
      await typeBill(tester, 'purchase-reference', 'F-8');
      await tapBill(tester, 'purchase-save');
      final sent = purchases.sent.single;
      expect((sent.purchaseId, sent.expectedRevision, sent.reference), (id, before.revision, 'F-8'));
      expect((sent.originalDate, sent.dueOn), (DateTime(2026, 12, 5), DateTime(2027, 2, 3)));
      expect([for (final l in sent.lines) l.toJson()], [for (final l in _draft().lines) l.toJson()]);
      expect(orders.links, isEmpty, reason: 'the order stands as it was');
      expect((await purchases.fetchDetail('ws', id)).summary.reference, 'F-8');
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()} px a draft changed meanwhile keeps the entries until it is loaded again', (tester) async {
      final (purchases, id) = await _page(tester, _draft(date: DateTime(2026, 12, 5)), size: size);
      await tapBill(tester, 'purchase-edit');
      final held = await purchases.fetchDetail('ws', id);
      await purchases.saveDraft('ws', 'other', PurchaseBillDraft.withLines(
        purchaseId: id,
        expectedRevision: held.revision,
        reference: 'OTHER',
        originalDate: DateTime(2026, 12, 2),
        lines: _draft().lines,
      ));
      await typeBill(tester, 'purchase-reference', 'MINE');
      await tapBill(tester, 'purchase-save');
      expect(billField('purchase-changed-meanwhile'), findsOneWidget);
      expect(find.text('MINE'), findsOneWidget);
      await tapBill(tester, 'purchase-load-again');
      expect(find.text('MINE'), findsNothing);
      expect(find.text('OTHER'), findsOneWidget);
      await typeBill(tester, 'purchase-reference', 'MINE');
      await tapBill(tester, 'purchase-save');
      expect((await purchases.fetchDetail('ws', id)).summary.reference, 'MINE');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${size.width.toInt()} px a draft without a date is not sent, and gets its date in the form', (tester) async {
      final (purchases, id) = await _page(tester, _draft(), size: size);
      await tapBill(tester, 'purchase-submit');
      expect(find.byType(PurchaseBillDateMissing), findsOneWidget);
      await tapBill(tester, 'purchase-date-missing-edit');
      await tapBill(tester, 'purchase-save');
      expect(billField('purchase-problem-invoiceDate'), findsOneWidget);
      expect(purchases.sent, isEmpty);
      await tester.enterText(find.descendant(of: billField('purchase-invoice-date'), matching: find.byType(EditableText)), '12/20/2026');
      await tester.pumpAndSettle();
      await tapBill(tester, 'purchase-save');
      expect((await purchases.fetchDetail('ws', id)).summary.originalDate, DateTime(2026, 12, 20));
      await tapBill(tester, 'purchase-submit');
      expect((await purchases.fetchDetail('ws', id)).summary.state, PurchaseState.pending);
      expect(tester.takeException(), isNull);
    });
  }
}
