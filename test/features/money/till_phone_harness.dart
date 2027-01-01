// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till as a cashier opens it, for the tests of its small screens: the whole page over a published layout or without
// one, items at the prices the test names, a basket with as many lines as it asks, and the keyboard of a phone.
import 'dart:async';

import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// The sizes the till is read at: two phones, a phone held wide, a tablet and a desk.
const tillPhones = [Size(360, 640), Size(390, 844), Size(844, 390)];
const tillSizes = [...tillPhones, Size(768, 1024), Size(1440, 900)];

/// How high the keyboard of the tests is.
const tillKeyboard = 260.0;

/// An item of the test's shop: its price in cents, and whether it is weighed.
typedef TillGoods = ({String id, String name, int cents, bool weighed});

/// Twelve items: a long price, one per kilogram, one of four figures, and plain ones.
final tillGoods = <TillGoods>[
  (id: 'chair', name: 'Wooden folding chair with arms', cents: 12345, weighed: false),
  (id: 'ham', name: 'Country ham', cents: 12345, weighed: true),
  (id: 'oven', name: 'Oven', cents: 123456, weighed: false),
  for (var i = 0; i < 9; i++) (id: 'item-$i', name: 'Item number $i', cents: 1000 + i, weighed: false),
];

/// The layouts the tests open the till with.
enum TillTestLayout {
  /// No published layout: the keys made from the items.
  none,

  /// Items, function keys, the total, the pay keys, a keypad and a calculator; the basket stands beside or below.
  tools,

  /// The basket in a cell of the layout, with the total and the pay keys under it.
  basket,

  /// Two rows that fit above the basket of a tall phone, the total and the pay keys among them.
  small,
}

const _till = DrawerTill(id: 'till-1', name: 'Front', active: true);

TillCell _tool(TillWidgetKind kind, int col, int row, [int cols = 2, int rows = 1]) =>
    TillCell(kindWire: kind.wire, col: col, row: row, colSpan: cols, rowSpan: rows);

TillCell _fn(TillFunction f, int col, int row, [int cols = 1]) =>
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: col, row: row, colSpan: cols, params: {tillCellFunctionParam: f.wire});

TillCell _sells(TillGoods item, int col, int row) =>
    TillCell(kindWire: TillWidgetKind.itemKey.wire, col: col, row: row, params: tillItemKeyParams(item.id, item.name));

/// The grid of [layout], four columns wide.
TillGrid _grid(TillTestLayout layout) => switch (layout) {
  TillTestLayout.small => TillGrid(cols: 4, rows: 2, cells: [
    for (var i = 0; i < 4; i++) _sells(tillGoods[i], i, 0),
    _tool(TillWidgetKind.totalDisplay, 0, 1),
    _fn(TillFunction.payCash, 2, 1),
    _fn(TillFunction.payCard, 3, 1),
  ]),
  TillTestLayout.basket => TillGrid(cols: 4, rows: 8, cells: [
    _tool(TillWidgetKind.basket, 0, 0, 2, 6),
    for (var i = 0; i < 12; i++) _sells(tillGoods[i], 2 + i % 2, i ~/ 2),
    _tool(TillWidgetKind.totalDisplay, 0, 6),
    _fn(TillFunction.payCash, 0, 7),
    _fn(TillFunction.payCard, 1, 7),
    _fn(TillFunction.nextCustomer, 2, 7, 2),
  ]),
  _ => TillGrid(cols: 4, rows: 9, cells: [
    for (var i = 0; i < 12; i++) _sells(tillGoods[i], i % 4, i ~/ 4),
    _tool(TillWidgetKind.keypad, 0, 3, 2, 3),
    _tool(TillWidgetKind.calculator, 2, 3, 2, 3),
    _tool(TillWidgetKind.cashNotes, 0, 6),
    _tool(TillWidgetKind.customerNote, 2, 6),
    _fn(TillFunction.quantityTimes, 0, 7),
    _fn(TillFunction.priceOverride, 1, 7),
    _fn(TillFunction.depositReturn, 2, 7),
    _fn(TillFunction.nextCustomer, 3, 7),
    _tool(TillWidgetKind.totalDisplay, 0, 8),
    _fn(TillFunction.payCash, 2, 8),
    _fn(TillFunction.payCard, 3, 8),
  ]),
};

/// The Demo's till at the prices of [tillGoods]; it can be made to wait with its answer.
class TillAtPrices extends DemoTill {
  TillAtPrices({super.country = 'FR', super.currency = 'EUR', super.vatPercent = 20});

  /// While set, a basket is priced only once this completes.
  Completer<void>? holds;

  /// Thrown by the next price instead of an answer.
  Object? fails;

  @override
  Future<TillDraft> draft(
    String workspaceId, {
    required String requestId,
    required List<TillLine> lines,
    String? receiptId,
    int? expectedRevision,
    TillDraftHeader header = const TillDraftHeader(),
  }) async {
    await holds?.future;
    final failure = fails;
    fails = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    final cents = {for (final g in tillGoods) g.id: g.cents};
    final amounts = [for (final l in lines) (cents[l.itemId]! * double.parse(l.quantity)).round()];
    final gross = amounts.fold(0, (a, b) => a + b);
    final tax = (gross / 6).round();
    _asked = TillTotals(netMinor: gross - tax, taxMinor: tax, grossMinor: gross, currency: currency);
    return TillDraft(
      receiptId: receiptId ?? 'receipt-1',
      revision: (expectedRevision ?? 0) + 1,
      totals: _asked,
      lines: [for (var i = 0; i < lines.length; i++) TillPricedLine(label: lines[i].name, grossMinor: amounts[i], quantity: lines[i].quantity)],
      issueReceipt: 'supported',
    );
  }

  /// The totals of the last draft: what the sale is made at.
  late TillTotals _asked;

  @override
  Future<TillSold> finalize(
    String workspaceId, {
    required String requestId,
    required String receiptId,
    required int expectedRevision,
    required List<TillTender> tenders,
  }) async => TillSold(receiptId: receiptId, number: 'R-00001', totals: _asked);
}

/// The items of the shop as the till reads them.
class _Stock extends DemoStockQueries {
  _Stock() : super(DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1')));

  @override
  Future<List<StockItem>> items(String workspaceId) async => [
    for (final g in tillGoods) StockItem(id: g.id, name: g.name, unit: g.weighed ? 'kg' : 'piece', soldByWeight: g.weighed),
  ];
}

/// Lets the reads, the sheets and the till's own queue run.
Future<void> tillSettle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the till at [size] with [lines] lines in its basket; with [scan] it has the scan field. [passes] are the keys that
/// hand a pass to the customer, [customers] the people a sale can name.
Future<TillAtPrices> openTillOnAPhone(
  WidgetTester tester, {
  required Size size,
  TillTestLayout layout = TillTestLayout.none,
  double text = 1,
  int lines = 0,
  bool scan = false,
  Locale locale = const Locale('en'),
  List<TillKey> passes = const [],
  List<TillCustomer> customers = const [],
}) async {
  await loadRealFonts();
  final store = DemoTillLayouts(items: {for (final g in tillGoods) g.id});
  if (layout != TillTestLayout.none) {
    final page = TillPage(name: 'Sale', grids: {for (final s in TillLayoutSize.classes) s: _grid(layout)});
    final v = await store.save('ws-1', requestId: 'r1', tillId: _till.id, layout: TillLayout(name: 'Front', pages: [page]), expectedVersion: 0);
    await store.publish('ws-1', requestId: 'r2', tillId: _till.id, expectedVersion: v);
  }
  final drawer = DemoTillDrawer(tills: [_till]);
  await drawer.openSession('ws-1', requestId: 'o', tillId: _till.id, floatMinor: 0);
  final till = TillAtPrices();
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    locale: locale,
    textScale: text,
    theme: DeskiloTheme.light(),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.issueInvoices, WorkspacePermission.overrideTillPrice}),
      stockQueriesProvider.overrideWithValue(_Stock()),
      stockScanningProvider.overrideWithValue(scan),
      servicesProvider.overrideWith((ref) async => [
        for (final g in tillGoods) ServiceItem(id: g.id, workspaceId: 'ws-1', name: g.name, priceCents: g.cents, active: true, stockable: true),
      ]),
      tillPortProvider.overrideWithValue(till),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillSessionsEnabledProvider.overrideWithValue(true),
      tillLayoutPortProvider.overrideWithValue(store),
      tillLayoutsOnProvider.overrideWithValue(true),
      tillPassKeysProvider.overrideWith((ref, workspaceId) => passes),
      tillCustomersProvider.overrideWith((ref, workspaceId) => AsyncData(customers)),
    ],
  );
  await tillSettle(tester);
  for (var i = 0; i < lines; i++) {
    final g = i == 0 ? tillGoods.first : tillGoods[2 + i];
    unawaited(tillSessionOf(tester).add(itemId: g.id, name: g.name, unit: 'piece'));
    await tillSettle(tester);
  }
  return till;
}

/// The sale on the screen.
TillSession tillSessionOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(TillRoute))).read(tillSessionProvider('ws-1'));

/// Opens the keyboard of the phone, or with [open] false closes it.
Future<void> tillKeyboardOpen(WidgetTester tester, {bool open = true}) async {
  tester.view.viewInsets = open ? const FakeViewPadding(bottom: tillKeyboard) : FakeViewPadding.zero;
  addTearDown(tester.view.resetViewInsets);
  await tillSettle(tester);
}

/// Opens the tool [kind] of a layout where its cell shows it as one key; nothing to do where the tool stands in its cell.
Future<void> openTillTool(WidgetTester tester, TillWidgetKind kind) async {
  final key = tillPart('till-tool-${kind.wire}');
  if (key.evaluate().isEmpty) return;
  await tester.ensureVisible(key);
  await tester.pump();
  await tester.tap(key);
  await tillSettle(tester);
}

/// Closes the keypad opened over the till; nothing to do where it stands in its cell.
Future<void> closeTillKeypad(WidgetTester tester) async {
  final done = tillPart('till-keypad-done');
  if (done.evaluate().isEmpty) return;
  await tester.tap(done);
  await tillSettle(tester);
}

/// The widget of [key].
Finder tillPart(String key) => find.byKey(ValueKey(key));

/// The part of the window that can be seen: above the keyboard, where it is open.
Rect tillInSight(WidgetTester tester) =>
    Offset.zero & Size(tester.view.physicalSize.width, tester.view.physicalSize.height - tester.view.viewInsets.bottom);
