// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Refused goods on the page of a purchase order: the delivery asks whether the supplier sends others, a linked supplier says it
// itself, the answer is changed later, and the credit note is offered for goods that do not come again only.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_goods_again.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_lines.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_receipt_actions.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'purchase_bill_form_kit.dart';
import 'supplier_credit_note_kit.dart';

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 11, 4);

/// The orders, with every delivery as it was sent.
class _Orders extends FakePurchaseOrderRepository {
  _Orders() : super(suppliers: () => const [], services: () => const [], now: () => _today, currency: 'EUR');

  final List<PurchaseOrderReceiptDraft> sent = [];

  @override
  Future<PurchaseOrder> recordReceipt(String workspaceId, String requestId, PurchaseOrderReceiptDraft draft) {
    sent.add(draft);
    return super.recordReceipt(workspaceId, requestId, draft);
  }
}

/// An order of 8 desks, [accepted] in, [refused] refused and [again] of them sent again.
PurchaseOrder _order(String state, {int accepted = 0, int refused = 0, int again = 0}) => PurchaseOrder.fromJson({
  'id': 'o1', 'reference': '2026-0004', 'supplier_id': 's1', 'supplier_name': 'Boismont', 'state': state, 'currency': 'EUR', 'revision': 1,
  'lines': [
    {'line_no': 1, 'description': 'Desk', 'quantity': 8, 'unit_price_cents': 100, 'received_quantity': accepted, 'rejected_quantity': refused, 'replaced_quantity': again},
  ],
});

final _shared = Counterpart.fromJson(const {
  'id': 'c1', 'side': 'buyer', 'partner_name': 'Boismont', 'origin': 'purchase_order', 'received': false,
  'state': 'linked', 'version': 1, 'revision': 1, 'proposed_at': '2026-12-22T09:00:00Z',
  'payload': {'reference': 'PO-4', 'currency': 'EUR', 'net_cents': 100, 'lines': <Object?>[]},
  'documents': {'purchase_order': 'o1'},
});

/// The page's part of [order], read again after each command; shared with its supplier when [linked].
Future<_Orders> _pump(WidgetTester tester, PurchaseOrder order, {bool linked = false}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Orders()..orders.add(order);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
        purchaseOrderRepositoryProvider.overrideWithValue(repo),
        counterpartsProvider.overrideWith((ref, _) async => [if (linked) _shared]),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              ref.watch(counterpartsProvider('ws-1'));
              final now = ref.watch(purchaseOrdersProvider('ws-1')).value?.firstOrNull;
              return now == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(child: PurchaseOrderReceiptActions(order: now, workspaceId: 'ws-1', canWrite: true));
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Opens the delivery and refuses three of the eight.
Future<void> _refuseThree(WidgetTester tester) async {
  await _tap(tester, 'purchase-order-receive-2026-0004');
  if (_key('purchase-order-receive-different').evaluate().isNotEmpty) await _tap(tester, 'purchase-order-receive-different');
  await tester.enterText(_key('purchase-order-receive-rejected-1'), '3');
  await tester.pumpAndSettle();
  await tester.enterText(_key('purchase-order-receive-reason-1'), 'Scratched');
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a delivery with refused goods is recorded only once it is said whether others come', (tester) async {
    final repo = await _pump(tester, _order('sent'));
    await _refuseThree(tester);
    await _tap(tester, 'purchase-order-receive-confirm');
    expect(repo.sent, isEmpty, reason: 'nothing is chosen in advance, and nothing goes off without an answer');
    expect(find.text(_en.purchaseGoodsAgainMissing), findsOneWidget);
    await _tap(tester, 'purchase-order-receive-again-yes-1');
    expect(find.text(_en.purchaseGoodsAgainMissing), findsNothing, reason: 'it is answered');
    await _tap(tester, 'purchase-order-receive-confirm');
    expect(repo.sent.single.toLines(), [
      {'line_no': 1, 'quantity': '5', 'rejected_quantity': '3', 'rejection_reason': 'Scratched', 'again': true},
    ], reason: 'the receipt and the answer go off in one act');
    expect(find.text(_en.purchaseGoodsAgainCount('3')), findsOneWidget, reason: 'the line says how many come again');
  });

  testWidgets('of an order shared with its supplier nothing is asked: the supplier says it', (tester) async {
    final repo = await _pump(tester, _order('sent'), linked: true);
    await _refuseThree(tester);
    expect(find.text(_en.purchaseGoodsAgainLinked('Boismont')), findsOneWidget);
    expect(_key('purchase-order-receive-again-1'), findsNothing);
    await _tap(tester, 'purchase-order-receive-confirm');
    expect(repo.sent.single.toLines().single.containsKey('again'), isFalse);
  });

  testWidgets('closed goods are sent again after all, and closed again only once it is confirmed', (tester) async {
    final repo = await _pump(tester, _order('received', accepted: 5, refused: 3));
    await _tap(tester, 'purchase-order-again-open-1');
    expect((repo.orders.single.state, repo.orders.single.lines.single.remaining.text), (PurchaseOrderState.partlyReceived, '3'));
    expect(find.text(_en.purchaseGoodsAgainCount('3')), findsOneWidget);
    await _tap(tester, 'purchase-order-again-stop-1');
    expect(find.byType(StopGoodsAgainDialog), findsOneWidget, reason: 'asked first');
    await _tap(tester, 'purchase-order-again-stop-keep');
    expect(repo.orders.single.lines.single.replacedQuantity.text, '3', reason: 'kept');
    await _tap(tester, 'purchase-order-again-stop-1');
    await _tap(tester, 'purchase-order-again-stop-confirm');
    expect((repo.orders.single.state, repo.orders.single.lines.single.replacedQuantity.text), (PurchaseOrderState.received, '0'));
  });

  testWidgets('on a phone the two answers of the question stand on one line, in German too', (tester) async {
    await loadRealFonts();
    await pumpApp(
      tester,
      const StopGoodsAgainDialog(quantity: '3 Stück', item: 'Schreibtisch'),
      size: const Size(390, 844),
      locale: const Locale('de'),
      theme: DeskiloTheme.light(),
    );
    expect(find.text(AppLocalizationsDe().purchaseGoodsAgainStopConfirm), findsOneWidget);
    expect(
      tester.getCenter(_key('purchase-order-again-stop-confirm')).dy,
      tester.getCenter(_key('purchase-order-again-stop-keep')).dy,
    );
  });

  testWidgets('on a phone what was refused stands under the figures above it, with how much comes again below', (tester) async {
    await pumpApp(
      tester,
      Scaffold(body: PurchaseOrderLines(order: _order('partly_received', accepted: 5, refused: 3, again: 3))),
      size: const Size(390, 844),
      overrides: standardTestOverrides(),
    );
    final refused = tester.getTopLeft(find.text('3'));
    expect(refused.dx, tester.getTopLeft(find.text('5')).dx);
    expect(tester.getTopLeft(_key('purchase-order-again-1')).dx, refused.dx);
  });

  testWidgets('with large text the two quantities stand one under the other, each with its whole name', (tester) async {
    await loadRealFonts();
    // the longer names of the two
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await _pump(tester, _order('sent'));
    await _refuseThree(tester);
    double top(String field) => tester.getTopLeft(_key('purchase-order-receive-$field-1')).dy;
    expect(top('rejected'), top('line'), reason: 'side by side at the usual size');
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(top('rejected'), greaterThan(top('line')));
  });

  testWidgets('what the server refuses is said in words', (tester) async {
    final repo = await _pump(tester, _order('received', accepted: 5, refused: 3));
    repo.orders[0] = _order('closed', accepted: 5, refused: 3);
    await _tap(tester, 'purchase-order-again-open-1');
    expect(tester.widget<Text>(_key('purchase-order-again-refused')).data, _en.orderRestRefusedClosed);
  });

  testWidgets('on a shared order the buyer has no such button', (tester) async {
    await _pump(tester, _order('received', accepted: 5, refused: 3), linked: true);
    expect(_key('purchase-order-goods-again'), findsNothing);
  });

  for (final (again, offered) in [('0', true), ('5', false)]) {
    testWidgets('five rejected and billed, $again come again: the credit note is ${offered ? '' : 'not '}offered', (tester) async {
      final l = noteOrder.lines.single;
      final order = PurchaseOrder(
        id: noteOrder.id, reference: noteOrder.reference, supplierId: noteOrder.supplierId, supplierName: noteOrder.supplierName,
        state: offered ? PurchaseOrderState.received : PurchaseOrderState.partlyReceived, currency: 'EUR', revision: 1,
        lines: [
          PurchaseOrderLine(
            lineNo: 1, serviceId: l.serviceId, description: l.description, quantity: l.quantity, unit: l.unit, unitPriceCents: l.unitPriceCents,
            vatRatePercent: l.vatRatePercent, receivedQuantity: l.receivedQuantity, rejectedQuantity: l.rejectedQuantity,
            replacedQuantity: ExactQuantity.parse(again),
          ),
        ],
      );
      await pumpBill(
        tester,
        PurchaseOrderReceiptActions(order: order, workspaceId: 'ws', canWrite: true),
        purchases: NotePurchases([noteBill('bill-1')]),
        orders: noteOrders(),
      );
      expect(_key('purchase-order-credit-${order.reference}'), offered ? findsOneWidget : findsNothing);
    });
  }
}
