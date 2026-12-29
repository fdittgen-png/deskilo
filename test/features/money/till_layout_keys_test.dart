// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the till draws its published layout: an item key rings its item up, a key whose item is no longer sold says
// so and is disabled (never a crash), Take cash and Next customer call the till's own commands; with till layouts off,
// or no published layout, the till keeps the generated keys of #4366 unchanged.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_receipt_printer.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_layouts.dart';
import 'package:deskilo/core/demo/demo_receipt_printer_overrides.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_layout.dart';
import 'package:deskilo/features/money/presentation/till_layout/till_layout_keys.dart';
import 'package:deskilo/features/money/presentation/till_selection.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/features/money/providers/till_printer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/real_async.dart';
import 'till_phone_harness.dart' show closeTillKeypad, openTillTool;

final _en = AppLocalizationsEn();
const _till = 'till-1';
const _milk = TillKey(id: 'demo-item-milk', name: 'Oat milk', unit: 'l');

/// A store whose published layout of [_till] holds the milk, a key of an item no longer sold, Take cash and Next customer.
Future<DemoTillLayouts> _published() async {
  final store = DemoTillLayouts(items: {'demo-item-milk', 'demo-item-gone'});
  final grid = TillGrid(cols: 4, rows: 5, cells: [
    TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('demo-item-milk', 'Oat milk')),
    TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 1, row: 0, params: tillItemKeyParams('demo-item-gone', 'Old bread')),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 0, row: 1, params: const {tillCellFunctionParam: 'pay_cash'}),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 1, row: 1, params: const {tillCellFunctionParam: 'next_customer'}),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 2, row: 0, params: const {tillCellFunctionParam: 'price_override'}),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 3, row: 0, params: const {tillCellFunctionParam: 'line_discount'}),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 2, row: 1, params: const {tillCellFunctionParam: 'reprint_last'}),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 3, row: 1, params: const {tillCellFunctionParam: 'open_drawer'}),
    TillCell(kindWire: TillWidgetKind.keypad.wire, col: 0, row: 2, colSpan: 2, rowSpan: 3),
    TillCell(kindWire: TillWidgetKind.calculator.wire, col: 2, row: 2, colSpan: 2, rowSpan: 3),
  ]);
  final layout = TillLayout(name: 'Front', pages: [TillPage(name: 'Sale', grids: {for (final s in TillLayoutSize.values) s: grid})]);
  final v = await store.save('ws-1', requestId: 'r1', tillId: _till, layout: layout, expectedVersion: 0);
  await store.publish('ws-1', requestId: 'r2', tillId: _till, expectedVersion: v);
  return store;
}

late TillSession _session;

/// #4448 -- the till side of a layout (render, keypad, calculator) on a phone, a tablet and a desk; null is the default size.
const _sizes = [Size(390, 844), Size(1024, 768), Size(1440, 900)];
Size? _size;

/// The session's queue runs in the test's own time: a few frames carry a command through the Demo till.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

late DemoReceiptPrinter _printer;

Future<List<String>> _open(WidgetTester tester, DemoTillLayouts store, {required bool on, bool printing = false, Set<WorkspacePermission> permissions = const {}, TillDrawerPort? drawer}) async {
  _printer = DemoReceiptPrinter();
  final calls = <String>[];
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
  _session = TillSession(port: till, workspaceId: 'ws-1');
  await pumpApp(
    tester,
    size: _size,
    Scaffold(
      body: TillKeysOrLayout(
        tillId: _till,
        items: const AsyncValue.data([_milk]),
        session: _session,
        onTap: (k, typed) => calls.add('tap ${k.id} ${typed ?? '-'}'),
        onPayCash: ([given]) => calls.add(given == null ? 'pay' : 'pay $given'),
      ),
    ),
    overrides: [
      ...standardTestOverrides(),
      tillLayoutPortProvider.overrideWithValue(store),
      tillLayoutsOnProvider.overrideWithValue(on),
      tillPortProvider.overrideWithValue(till),
      tillPrinterOnProvider.overrideWithValue(printing),
      myPermissionsProvider.overrideWithValue(permissions),
      tillPrinterStoreProvider.overrideWithValue(DemoTillPrinterStore()),
      receiptSenderProvider.overrideWith((ref, s) => _printer),
      // the till's drawer left to its device's printer unless a test names another way
      tillDrawerPortProvider.overrideWithValue(drawer ?? DemoTillDrawer(tills: [const DrawerTill(id: _till, name: 'Front', active: true)])),
    ],
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return calls;
}

/// #4543 -- a published layout with the basket and the payment keys only: nothing to sell.
Future<DemoTillLayouts> _payOnly() async {
  final store = DemoTillLayouts();
  final grid = TillGrid(cols: 4, rows: 6, cells: [
    TillCell(kindWire: TillWidgetKind.basket.wire, col: 0, row: 0, colSpan: 2, rowSpan: 2),
    TillCell(kindWire: TillWidgetKind.functionKey.wire, col: 2, row: 0, params: const {tillCellFunctionParam: 'pay_cash'}),
  ]);
  final layout = TillLayout(name: 'Pay only', pages: [TillPage(name: 'Sale', grids: {for (final s in TillLayoutSize.values) s: grid})]);
  final v = await store.save('ws-1', requestId: 'r1', tillId: _till, layout: layout, expectedVersion: 0);
  await store.publish('ws-1', requestId: 'r2', tillId: _till, expectedVersion: v);
  return store;
}

void main() {
  testWidgets('#4543 a published layout with nothing to sell leaves the till its generated keys', (tester) async {
    final calls = await _open(tester, await tester.runAsync(_payOnly) as DemoTillLayouts, on: true);
    expect(find.byKey(const ValueKey('till-keys')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-layout-keys')), findsNothing);
    await tester.tap(find.text('Oat milk'));
    expect(calls, ['tap demo-item-milk -']);
  });

  test('#4543 a layout sells with an item key or a category key, and not with the basket and payment keys alone', () {
    TillLayout of(List<TillCell> cells) => TillLayout(name: 'L', pages: [TillPage(name: 'P', grids: {TillLayoutSize.tablet: TillGrid(cols: 4, rows: 4, cells: cells)})]);
    expect(of([TillCell(kindWire: TillWidgetKind.basket.wire, col: 0, row: 0)]).sells, isFalse);
    expect(of([TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('i', 'I'))]).sells, isTrue);
    expect(of([TillCell(kindWire: TillWidgetKind.categoryKey.wire, col: 0, row: 0, params: tillCategoryKeyParams(0, 'Drinks'))]).sells, isTrue);
  });

  for (final size in _sizes) {
    group('at ${size.width.toInt()}', () {
      setUp(() => _size = size);
      tearDown(() => _size = null);

  testWidgets('the published layout rings up its item, runs its function keys, and disables a key no longer sold', (tester) async {
    final calls = await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    expect(find.byKey(const ValueKey('till-layout-keys')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-keys')), findsNothing);
    await tester.tap(find.text('Oat milk'));
    await tester.ensureVisible(find.text(_en.tillPayCash));
    await tester.tap(find.text(_en.tillPayCash));
    expect(calls, ['tap demo-item-milk -', 'pay']);
    final gone = find.byKey(const ValueKey('till-layout-key-1'));
    expect(find.descendant(of: gone, matching: find.textContaining(_en.tillLayoutGone)), findsOneWidget);
    expect(tester.widget<OutlinedButton>(gone).onPressed, isNull);
  });

  testWidgets('a quantity typed on the keypad goes with the next item, once', (tester) async {
    final calls = await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    await openTillTool(tester, TillWidgetKind.keypad);
    for (final k in ['1', '.', '5']) {
      await tester.ensureVisible(find.byKey(ValueKey('till-keypad-$k')));
      await tester.tap(find.byKey(ValueKey('till-keypad-$k')));
      await tester.pump();
    }
    expect(tester.widget<Text>(find.byKey(const ValueKey('till-keypad-shown'))).data, '1.5');
    final opened = find.byKey(const ValueKey('till-keypad-done')).evaluate().isNotEmpty;
    await closeTillKeypad(tester);
    expect(find.byKey(const ValueKey('till-tool-typed')), opened ? findsOneWidget : findsNothing, reason: 'the key of a small cell says what is typed');
    await tester.ensureVisible(find.text('Oat milk'));
    await tester.tap(find.text('Oat milk'));
    await tester.tap(find.text('Oat milk'));
    expect(calls, ['tap demo-item-milk 1.5', 'tap demo-item-milk -']);
  });

  testWidgets('the calculator puts its result onto the last line as its quantity', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    await tester.runAsync(() => _session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
    await openTillTool(tester, TillWidgetKind.calculator);
    for (final k in ['till-calc-2', 'till-calc-multiply', 'till-calc-3', 'till-calc-equals']) {
      await tester.ensureVisible(find.byKey(ValueKey(k)));
      await tester.tap(find.byKey(ValueKey(k)));
      await tester.pump();
    }
    expect(tester.widget<Text>(find.byKey(const ValueKey('till-calc-shown'))).data, '6');
    await tester.ensureVisible(find.byKey(const ValueKey('till-calc-push')));
    await tester.tap(find.byKey(const ValueKey('till-calc-push')));
    await tester.runAsync(() => untilReal(() => _session.state.value.lines.last.quantity == '6', what: 'the quantity onto the last line'));
    expect(_session.state.value.lines.last.quantity, '6');
  });

  testWidgets('#4448 the calculator works on the line the cashier touched, else the last; a basket that changed forgets the touch', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    unawaited(_session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
    await _settle(tester);
    unawaited(_session.add(itemId: 'demo-item-beans', name: 'Beans', unit: 'kg'));
    await _settle(tester);
    final selection = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('till-layout-keys')))).read(tillSelectionProvider)..select(0, _session.state.value.lines);
    await openTillTool(tester, TillWidgetKind.calculator);
    for (final k in ['till-calc-2', 'till-calc-multiply', 'till-calc-3', 'till-calc-equals']) {
      await tester.ensureVisible(find.byKey(ValueKey(k)));
      await tester.tap(find.byKey(ValueKey(k)));
      await tester.pump();
    }
    await tester.ensureVisible(find.byKey(const ValueKey('till-calc-push')));
    await tester.tap(find.byKey(const ValueKey('till-calc-push')));
    await _settle(tester);
    expect([for (final l in _session.state.value.lines) l.quantity], ['6', '1'], reason: 'the touched line, not the last one');
    // a line taken out: the touch lapses and the last line is the target again
    unawaited(_session.remove(1));
    await _settle(tester);
    expect(selection.selectedIn(_session.state.value.lines), isNull);
    expect(selection.targetIn(_session.state.value.lines), 0);
  });

  testWidgets('#4448 the calculator sets a price only for a member with the price-override right: without it the push is refused in words, with it the dialog asks the reason', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    unawaited(_session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
    await _settle(tester);
    final before = _session.state.value.draft?.totals.grossMinor;
    await openTillTool(tester, TillWidgetKind.calculator);
    for (final k in ['till-calc-1', 'till-calc-.', 'till-calc-5', 'till-calc-equals']) {
      await tester.ensureVisible(find.byKey(ValueKey(k)));
      await tester.tap(find.byKey(ValueKey(k)));
      await tester.pump();
    }
    // the words of both buttons are whole, on two lines where the cell is narrow
    for (final words in [_en.tillLayoutCalcPrice, _en.tillLayoutCalcPush]) {
      expect(tester.renderObject<RenderParagraph>(find.descendant(of: find.text(words), matching: find.byType(RichText))).didExceedMaxLines, isFalse, reason: words);
    }
    await tester.ensureVisible(find.byKey(const ValueKey('till-calc-price')));
    await tester.tap(find.byKey(const ValueKey('till-calc-price')));
    await _settle(tester);
    await tester.pump();
    expect(find.text(_en.tillPriceNotAllowed), findsOneWidget, reason: 'without the right: refused in words');
    expect(find.byKey(const ValueKey('till-price-amount')), findsNothing, reason: 'and no price dialog opens');
    expect(_session.state.value.draft?.totals.grossMinor, before, reason: 'the line keeps the item\'s price');

    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true, permissions: {WorkspacePermission.overrideTillPrice});
    unawaited(_session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
    await _settle(tester);
    await openTillTool(tester, TillWidgetKind.calculator);
    for (final k in ['till-calc-1', 'till-calc-.', 'till-calc-5', 'till-calc-equals']) {
      await tester.ensureVisible(find.byKey(ValueKey(k)));
      await tester.tap(find.byKey(ValueKey(k)));
      await tester.pump();
    }
    await tester.ensureVisible(find.byKey(const ValueKey('till-calc-price')));
    await tester.tap(find.byKey(const ValueKey('till-calc-price')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.descendant(of: find.byKey(const ValueKey('till-price-amount')), matching: find.byType(TextField))).controller!.text, '1.5');
    await tester.enterText(find.byKey(const ValueKey('till-price-reason')), 'end of day');
    await tester.tap(find.byKey(const ValueKey('till-price-confirm')));
    await _settle(tester);
    expect(_session.state.value.draft?.totals.grossMinor, 150);
  });
    });
  }

  testWidgets('a category key opens the page it names', (tester) async {
    final store = DemoTillLayouts(items: {'demo-item-milk'});
    TillGrid grid(List<TillCell> cells) => TillGrid(cols: 2, rows: 1, cells: cells);
    final layout = TillLayout(name: 'Bar', pages: [
      TillPage(name: 'Drinks', grids: {for (final s in TillLayoutSize.values) s: grid([
        TillCell(kindWire: TillWidgetKind.categoryKey.wire, col: 0, row: 0, params: tillCategoryKeyParams(1, 'To food')),
      ])}),
      TillPage(name: 'Food', grids: {for (final s in TillLayoutSize.values) s: grid([
        TillCell(kindWire: TillWidgetKind.itemKey.wire, col: 0, row: 0, params: tillItemKeyParams('demo-item-milk', 'Oat milk')),
      ])}),
    ]);
    await tester.runAsync(() async {
      final v = await store.save('ws-1', requestId: 'c1', tillId: _till, layout: layout, expectedVersion: 0);
      await store.publish('ws-1', requestId: 'c2', tillId: _till, expectedVersion: v);
    });
    await _open(tester, store, on: true);
    expect(find.text('Oat milk'), findsNothing);
    await tester.tap(find.text('To food'));
    await tester.pump();
    expect(find.text('Oat milk'), findsOneWidget);
  });

  testWidgets('Price override asks the price and its reason for the last line; Discount asks a percentage', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    await tester.tap(find.text(_en.tillLayoutFnPrice));
    await tester.pumpAndSettle();
    expect(find.text(_en.tillRingUpFirst), findsOneWidget, reason: 'an empty basket has no line to price');
    // the basket filled in the test's own time, where the session's queue then runs with the frames
    unawaited(_session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
    await _settle(tester);
    await tester.tap(find.text(_en.tillLayoutFnPrice));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('till-price-amount')), '1.5');
    await tester.enterText(find.byKey(const ValueKey('till-price-reason')), 'end of day');
    await tester.tap(find.byKey(const ValueKey('till-price-confirm')));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(_session.state.value.draft?.totals.grossMinor, 150);
    expect(_session.state.value.lines.single.priceReason, 'end of day');

    await tester.tap(find.text(_en.tillLayoutFnDiscount));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('till-discount-percent')), '10');
    await tester.tap(find.byKey(const ValueKey('till-price-confirm')));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(_session.state.value.draft?.totals.grossMinor, 189);
    expect(_session.state.value.lines.single.price, isNull, reason: 'a discount replaces a changed price');
  });

  testWidgets('Reprint shows the last sale again marked as its copy, and says so when there is none', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    await tester.tap(find.text(_en.tillLayoutFnReprint));
    await tester.pumpAndSettle();
    expect(find.text(_en.tillNothingToReprint), findsOneWidget);
    unawaited(_session.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
    await _settle(tester);
    unawaited(_session.payCash(10000));
    await _settle(tester);
    expect(_session.lastSold, isNotNull);
    await tester.tap(find.text(_en.tillLayoutFnReprint));
    await tester.pumpAndSettle();
    expect(find.text(_en.tillReceiptCopy('1')), findsOneWidget);
  });

  testWidgets('Open drawer opens the drawer the printer drives, only where the business prints its receipts', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true);
    final key = find.widgetWithText(FilledButton, _en.tillLayoutFnDrawer);
    await tester.ensureVisible(key);
    expect(tester.widget<FilledButton>(key).onPressed, isNull, reason: 'no printing, no drawer');

    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true, printing: true);
    await tester.ensureVisible(key);
    await tester.tap(key);
    await tester.pumpAndSettle();
    expect(_printer.jobs, hasLength(1));
    expect(find.text(_en.tillDrawerOpened), findsOneWidget);
  });

  testWidgets('#4368 Open drawer kicks no printer when the till names nothing or its board for its drawer, and says so', (tester) async {
    for (final transport in [TillDrawerTransport.none, TillDrawerTransport.terminal]) {
      final drawer = DemoTillDrawer(tills: [DrawerTill(id: _till, name: 'Front', active: true, drawerTransport: transport)]);
      await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: true, printing: true, drawer: drawer);
      final key = find.widgetWithText(FilledButton, _en.tillLayoutFnDrawer);
      await tester.ensureVisible(key);
      await tester.tap(key);
      await _settle(tester);
      expect(_printer.jobs, isEmpty, reason: '$transport');
      expect(find.text(_en.tillDrawerNotPrinter), findsOneWidget, reason: '$transport');
      expect(find.text(_en.tillDrawerOpened), findsNothing);
    }
  });

  testWidgets('with till layouts off, the till keeps its generated keys', (tester) async {
    await _open(tester, await tester.runAsync(_published) as DemoTillLayouts, on: false);
    expect(find.byKey(const ValueKey('till-keys')), findsOneWidget);
    expect(find.byKey(const ValueKey('till-layout-keys')), findsNothing);
  });

  testWidgets('a till without a published layout keeps its generated keys', (tester) async {
    await _open(tester, DemoTillLayouts(), on: true);
    expect(find.byKey(const ValueKey('till-keys')), findsOneWidget);
  });
}
