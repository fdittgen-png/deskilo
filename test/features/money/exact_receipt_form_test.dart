// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4963 -- on the order's card, an order of 0.3 kg of beans received 0.1, then what is left: the form offers the 0.2
// left (in the member's own decimal mark, never 0.19999999999999998) and records it, so the order is received. With
// "also put away" the 0.3 kg are in stock, one movement per receipt line. A comma locale and a point locale agree.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/purchase_order_stock_seam.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_receipt_form.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/presentation/purchase_order_stock_seam_impl.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/purchase_orders_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 11, 4);

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

typedef _World = ({FakePurchaseOrderRepository repo, FakeSupplierRepository suppliers, DemoStockConfigCommands config, DemoStockLedger ledger});

/// 0.3 kg of the shop's coffee beans.
const _beans = [
  PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Coffee beans', quantity: 0.3, unit: 'kg', unitPriceCents: 900),
];

/// Six kilos of beans, two bottles of syrup and twelve litres of milk: three items the shop keeps in stock.
const _threeItems = [
  PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Coffee beans', quantity: 6, unit: 'kg', unitPriceCents: 900),
  PurchaseOrderLineDraft(serviceId: 'demo-item-syrup', description: 'Syrup', quantity: 2, unit: 'l', unitPriceCents: 410),
  PurchaseOrderLineDraft(serviceId: 'demo-item-milk', description: 'Oat milk', quantity: 12, unit: 'l', unitPriceCents: 120),
];

/// A sent order to Alpha of [lines], in [currency].
Future<_World> _world([List<PurchaseOrderLineDraft> lines = _beans, String currency = 'EUR']) async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws-1', const SupplierDraft(name: 'Alpha'));
  final repo = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today, currency: currency);
  final o = await repo.save(
    'ws-1',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: lines,
    ),
  );
  await repo.markSent('ws-1', o.id, o.revision, 'sent');
  final config = DemoStockConfigCommands('ws-1');
  config.homePlaces['demo-item-beans'] = 'demo-place-main';
  return (repo: repo, suppliers: suppliers, config: config, ledger: DemoStockLedger('ws-1', config));
}

Widget _app(_World w, String locale) => purchaseOrdersApp([
  appFormatProvider.overrideWithValue(AppFormat(locale: locale, currencyCode: 'EUR')),
  currentWorkspaceProvider.overrideWith((ref) async => _workspace),
  myMemberProvider.overrideWith((ref) async => null),
  myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageStock}),
  enabledFeaturesSyncProvider.overrideWithValue({
    WorkspaceFeature.purchases,
    WorkspaceFeature.purchaseOrders,
    WorkspaceFeature.stockManagement,
    WorkspaceFeature.stockReceiving,
  }),
  supplierRepositoryProvider.overrideWithValue(w.suppliers),
  purchaseOrderRepositoryProvider.overrideWithValue(w.repo),
  purchaseOrderStockSeamProvider.overrideWithValue(const StockPurchaseOrderSeam()),
  stockQueriesProvider.overrideWithValue(DemoStockQueries(w.ledger)),
  stockConfigCommandsProvider.overrideWithValue(w.config),
  stockReceivingCommandsProvider.overrideWithValue(DemoStockReceivingCommands('ws-1', w.repo, w.config, w.ledger)),
  servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
  clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
]);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pump(); // the scroll that brings it into view
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

String _field(WidgetTester tester, String key) => tester
    .widget<TextField>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField)))
    .controller!
    .text;

/// Opens the delivery form, checks what it offers for the line, types [typed] when given, and records it.
Future<void> _receive(WidgetTester tester, {required String offered, String? typed, required bool putAway}) async {
  await _tap(tester, 'purchase-order-receive-2026-0001');
  await _tap(tester, 'purchase-order-receive-different');
  expect(_field(tester, 'purchase-order-receive-line-1'), offered, reason: 'what is left, in the member\'s format');
  if (typed != null) await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), typed);
  if (!putAway) await _tap(tester, 'purchase-order-receive-also');
  await _tap(tester, 'purchase-order-receive-confirm');
}

/// The delivery form of the one order, on a screen of [size].
Future<void> _openForm(WidgetTester tester, _World w, {Size size = const Size(1440, 2400)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(w, 'en_GB'));
  await _settle(tester);
  await openOrder(tester, '2026-0001');
  await _settle(tester);
  await _tap(tester, 'purchase-order-receive-2026-0001');
}

void main() {
  for (final (locale, mark) in [('en_GB', '.'), ('de_DE', ',')]) {
    for (final putAway in [false, true]) {
      testWidgets('$locale, ${putAway ? 'with' : 'without'} put-away: 0.1 then the 0.2 left of 0.3 kg is received', (tester) async {
        tester.view.physicalSize = const Size(1440, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final w = await _world();
        final before = w.ledger.balance('demo-item-beans', 'demo-place-main');
        final moves = w.ledger.movements.length;
        await tester.pumpWidget(_app(w, locale));
        await _settle(tester);
        await openOrder(tester, '2026-0001');
        await _settle(tester);
        await _receive(tester, offered: '0${mark}3', typed: '0${mark}1', putAway: putAway);
        expect(w.repo.orders.single.state, PurchaseOrderState.partlyReceived);
        await _receive(tester, offered: '0${mark}2', putAway: putAway);
        final o = w.repo.orders.single;
        expect((o.state, o.lines.single.remaining), (PurchaseOrderState.received, ExactQuantity.zero));
        expect(w.repo.receipts.map((r) => r.lines[1]?.text), ['0.1', '0.2']);
        expect(find.byKey(const ValueKey('purchase-order-receive-2026-0001')), findsNothing, reason: 'nothing is left to receive');
        final moved = w.ledger.balance('demo-item-beans', 'demo-place-main') - before;
        expect(moved, ExactQuantity.parse(putAway ? '0.3' : '0'));
        expect(w.ledger.movements.length - moves, putAway ? 2 : 0, reason: 'one movement per posted receipt line');
      });
    }
  }

  const twenty = [
    PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Coffee beans', quantity: 20, unit: 'kg', unitPriceCents: 900),
  ];

  for (final (name, size) in [('phone', const Size(390, 844)), ('tablet', const Size(768, 1024))]) {
    testWidgets('on a $name, 20 arrived and 5 rejected sends 15 accepted and 5 rejected, once the reason is said', (tester) async {
      await loadRealFonts(); // the two fields stand side by side where their names are whole
      final w = await _world(twenty);
      await _openForm(tester, w, size: size);
      expect(find.text(_en.stockPutAwayUsual('one', 'MAIN', 'order')), findsOneWidget);
      await _tap(tester, 'purchase-order-receive-different');
      expect(_field(tester, 'purchase-order-receive-line-1'), '20', reason: 'preset to what is left');
      expect(_field(tester, 'purchase-order-receive-rejected-1'), isEmpty);
      expect(find.byKey(const ValueKey('purchase-order-receive-reason-1')), findsNothing, reason: 'nothing is rejected yet');
      final arrived = tester.getRect(find.byKey(const ValueKey('purchase-order-receive-line-1')));
      final rejected = tester.getRect(find.byKey(const ValueKey('purchase-order-receive-rejected-1')));
      expect((rejected.top, rejected.left > arrived.right), (arrived.top, true), reason: 'the two fields stand side by side');
      expect(find.byKey(const ValueKey('purchase-order-receive-row-1')), size.width < 768 ? findsNothing : findsOneWidget);
      expect(find.byKey(const ValueKey('purchase-order-receive-card-1')), size.width < 768 ? findsOneWidget : findsNothing);

      await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-rejected-1')), '25');
      await _tap(tester, 'purchase-order-receive-confirm');
      expect(find.text(_en.purchaseOrderReceiveRejectedTooMany), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-rejected-1')), '5');
      await _settle(tester);
      expect(find.text(_en.purchaseOrderReceiveAccepted('15 kg')), findsOneWidget);
      await _tap(tester, 'purchase-order-receive-confirm');
      expect(find.text(_en.purchaseOrderReceiveRejectionReasonNeeded), findsOneWidget);
      expect(w.repo.receipts, isEmpty, reason: 'nothing is recorded without the reason');
      await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-reason-1')), 'Torn bags');
      await _tap(tester, 'purchase-order-receive-confirm');
      expect(w.repo.receipts, isEmpty, reason: 'nor before it is said whether others come for them');
      await _tap(tester, 'purchase-order-receive-again-yes-1');
      await _tap(tester, 'purchase-order-receive-confirm');

      final receipt = w.repo.receipts.single;
      expect(receipt.lines, {1: ExactQuantity.parse('15')});
      expect(receipt.rejected, {1: ReceiptRejection(quantity: ExactQuantity.parse('5'), reason: 'Torn bags', again: true)});
      expect(w.repo.orders.single.lines.single.replacedQuantity, ExactQuantity.parse('5'), reason: 'with the put-away in one act');
      expect(tester.takeException(), isNull, reason: 'nothing overflows');
    });
  }

  testWidgets('at 390 px three open lines fit, each with its own place, and the server\'s places are never offered', (tester) async {
    final w = await _world(_threeItems);
    w.config.homePlaces['demo-item-milk'] = 'demo-place-back';
    w.config.homePlaces.remove('demo-item-syrup');
    await _openForm(tester, w, size: const Size(390, 844));
    expect(find.text(_en.stockPutAwayUsual('none', '', 'order')), findsOneWidget, reason: 'the syrup has no place');
    await _tap(tester, 'purchase-order-receive-confirm');
    expect(find.text(_en.stockRequiredPlace), findsWidgets);
    expect(w.repo.receipts, isEmpty);
    for (final line in [1, 2, 3]) {
      expect(find.byKey(ValueKey('purchase-order-receive-card-$line')), findsOneWidget);
    }
    await _tap(tester, 'putaway-place');
    expect(find.textContaining('MAIN'), findsWidgets);
    for (final code in ['CUSTOMER', 'SUPPLIER', 'LOSS', 'TRANSIT']) {
      expect(find.textContaining(code), findsNothing);
    }
    expect(tester.takeException(), isNull, reason: 'nothing overflows');
  });

  testWidgets('an order in another currency has no known cost and says what to enter', (tester) async {
    final w = await _world(twenty, 'USD');
    await _openForm(tester, w);
    expect(find.text(_en.stockPutAwayUsual('one', 'MAIN', 'unknown')), findsOneWidget);
    await _tap(tester, 'purchase-order-receive-different');
    await _tap(tester, 'putaway-1-different');
    expect(find.text(_en.stockPutAwayCostForeign('USD', 'EUR')), findsOneWidget);
    expect(find.text(_en.stockPutAwayCost), findsOneWidget);
  });

  testWidgets('a business that keeps no stock is offered no place and no switch, and one press records the delivery', (tester) async {
    final w = await _world(_threeItems);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          appFormatProvider.overrideWithValue(const AppFormat(locale: 'en_GB', currencyCode: 'EUR')),
          supplierRepositoryProvider.overrideWithValue(w.suppliers),
          purchaseOrderRepositoryProvider.overrideWithValue(w.repo),
          clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) => TextButton(
              key: const ValueKey('open'),
              onPressed: () => PurchaseOrderReceiptForm.show(context, ref, workspaceId: 'ws-1', order: w.repo.orders.single),
              child: const Icon(Icons.add),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, 'open');
    expect(find.text(_en.purchaseOrderReceiveUsual), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-order-receive-also')), findsNothing);
    await _tap(tester, 'purchase-order-receive-confirm');
    expect(w.repo.receipts.single.lines.values.map((q) => q.text), ['6', '2', '12']);
  });

  testWidgets('three lines whose home place is MAIN are recorded with one press: 6, 2 and 12 are in MAIN', (tester) async {
    final w = await _world(_threeItems);
    for (final l in _threeItems) {
      w.config.homePlaces[l.serviceId!] = 'demo-place-main';
    }
    ExactQuantity held(String item) => w.ledger.balance(item, 'demo-place-main');
    final before = {for (final l in _threeItems) l.serviceId!: held(l.serviceId!)};
    await _openForm(tester, w);
    await _tap(tester, 'purchase-order-receive-confirm');
    expect(w.repo.orders.single.state, PurchaseOrderState.received);
    expect({for (final MapEntry(:key, :value) in before.entries) key: (held(key) - value).text}, {
      'demo-item-beans': '6',
      'demo-item-syrup': '2',
      'demo-item-milk': '12',
    });
  });
}
