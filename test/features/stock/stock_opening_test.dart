// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Enter what is on your shelves" on a phone and on a desk: the owner enters 14 chairs at 120.00 and the stock value
// says 1,680.00; an empty cost is not known; what moved is not listed; a line without a place is named and nothing is
// sent; an item kept by lot, by expiry date or with a tag on each piece asks for that in its line; 201 lines go in two
// requests, and neither a refusal nor a lost answer books anything twice.
import 'dart:async';

import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/format/date_input.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/domain/stock_trace.dart';
import 'package:deskilo/features/stock/presentation/stock_opening_page.dart';
import 'package:deskilo/features/stock/presentation/stock_value_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// What someone who may enter the opening stock and see its value holds.
const _owner = {
  WorkspacePermission.viewStock,
  WorkspacePermission.manageStock,
  WorkspacePermission.approveStockAdjustments,
  WorkspacePermission.viewFinances,
};

/// A shop with [names] on its shelves: it books an opening as the server does, all lines or none, and one request once.
class _Shop implements StockOperations, StockTraceReader {
  _Shop(
    this.names, {
    this.places = const ['MAIN'],
    this.moved = const {},
    this.tracking = const {},
    this.tagged = const {},
  });

  final List<String> names;
  final List<String> places;

  /// How the goods of an item are told apart (`lot`, `expiry`); an item that is not named here is not tracked.
  final Map<String, String> tracking;

  /// The items with a tag on each piece.
  final Set<String> tagged;

  /// The items with a movement.
  final Set<String> moved;

  /// Every request that arrived, by its id, with its lines, in order.
  final arrived = <({String id, List<StockOpeningLine> lines})>[];
  final booked = <String, List<StockOpeningLine>>{};

  /// What the next requests answer instead of booking: null books.
  final refusals = <Exception?>[];

  /// The answer to a request that is booked gets lost on its way this many times.
  int lostAnswers = 0;

  Iterable<StockOpeningLine> get lines => booked.values.expand((l) => l);

  @override
  Future<List<StockNeverMoved>> neverMoved(String workspaceId) async => [
    for (final n in names)
      if (!moved.contains(n) && !lines.any((l) => l.itemId == n)) (itemId: n, variantId: null, variantLabel: null),
  ];

  @override
  Future<StockCommandResult> openStock(
    String workspaceId,
    List<StockOpeningLine> lines,
    String requestId, {
    required String openingPlaceId,
  }) async {
    arrived.add((id: requestId, lines: lines));
    if (refusals.isNotEmpty) {
      if (refusals.removeAt(0) case final refusal?) throw refusal;
    }
    booked[requestId] = lines;
    if (lostAnswers > 0) {
      lostAnswers--;
      throw TimeoutException('no answer');
    }
    return (requestId: requestId, movements: lines.length, transferId: null, status: null);
  }

  @override
  Future<StockValuation> valuation(String workspaceId, {DateTime? at}) async => StockValuation(
    cutoff: DateTime(2026, 12, 24),
    calculatedAt: DateTime(2026, 12, 24),
    currency: 'EUR',
    movementsCounted: lines.length,
    knownTotalMinor: lines.fold(0, (sum, l) => sum + (l.totalCostMinor ?? 0)),
    lines: [
      for (final l in lines)
        if (l.totalCostMinor case final cost?)
          ValuationLine(itemId: l.itemId, quantity: ExactQuantity.parse(l.quantity), valueMinor: cost),
    ],
    linesTruncated: false,
    uncosted: const [],
    uncostedTruncated: false,
    complete: lines.every((l) => l.totalCostMinor != null),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The names of the shop's items.
class _Queries implements StockQueries {
  _Queries(this.shop);

  final _Shop shop;

  @override
  Future<List<StockItem>> items(String workspaceId) async => [
    for (final n in shop.names) StockItem(id: n, name: n, unit: 'pcs'),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The settings of the shop's items, and its places: those it names and the one an opening comes from.
class _Config implements StockConfigCommands {
  _Config(this.shop);

  final _Shop shop;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => StockItemConfig(
    itemId: itemId,
    revision: 1,
    stockable: true,
    purchasable: true,
    sellable: true,
    inventoryUnit: 'pcs',
    tracking: shop.tracking[itemId] ?? 'none',
    shelfLifeDays: null,
    units: const [],
    codes: const [],
  );

  @override
  Future<List<StockPlaceConfig>> places(String workspaceId) async => [
    for (final (kind, code) in [for (final p in shop.places) ('warehouse', p), ('opening', 'OPENING')])
      StockPlaceConfig(
        id: code,
        revision: 1,
        kind: kind,
        code: code,
        name: '',
        barcode: null,
        parentId: null,
        active: true,
        virtual: kind == 'opening',
      ),
  ];

  @override
  Future<StockHomes> homes(String workspaceId, List<String> itemIds) async =>
      (items: const <String, String>{}, variants: const <String, String>{});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The tag mode of the shop's items.
class _Groups implements ItemGroups {
  _Groups(this.shop);

  final _Shop shop;

  @override
  Future<ItemEffective> effective(String workspaceId, String itemId) async => ItemEffective(
    itemId: itemId,
    groupId: null,
    params: {if (shop.tagged.contains(itemId)) 'tag_mode': const EffectiveParam(value: 'per_unit', source: 'item')},
    problems: const [],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Shows [page] over [shop].
Future<void> _open(
  WidgetTester tester,
  _Shop shop, {
  Size size = _phone,
  Widget page = const StockOpeningPage(),
}) async {
  await pumpApp(
    tester,
    page,
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockOperationsProvider.overrideWithValue(shop),
      stockTraceReaderProvider.overrideWithValue(shop),
      stockQueriesProvider.overrideWithValue(_Queries(shop)),
      stockConfigCommandsProvider.overrideWithValue(_Config(shop)),
      itemGroupsProvider.overrideWithValue(_Groups(shop)),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, WorkspaceFeature.stockTags}),
      myPermissionsProvider.overrideWithValue(_owner),
    ],
  );
  await _settle(tester);
}

/// Lets the reads and the save answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The field named [key], as the person types into it.
Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText));

/// Presses Confirm and waits for its answer.
Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('stock-opening-confirm')));
  await _settle(tester);
}

/// Types 1 into the quantity of [count] lines, going from one to the next with Enter alone.
Future<void> _oneOfEach(WidgetTester tester, int count) async {
  await tester.showKeyboard(_field('stock-opening-1-quantity'));
  for (var i = 0; i < count; i++) {
    tester.testTextInput.enterText('1');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
  }
  await _settle(tester);
}

void main() {
  for (final (size, name) in [(_phone, 'a phone'), (_desk, 'a desk')]) {
    testWidgets('on $name the owner enters 14 chairs at 120.00 in MAIN, and the stock value says 1,680.00', (
      tester,
    ) async {
      final shop = _Shop(['Chair', 'Table']);
      await _open(tester, shop, size: size);
      expect(find.text('MAIN'), findsNWidgets(2));
      await tester.enterText(_field('stock-opening-1-quantity'), '14');
      await tester.enterText(_field('stock-opening-1-cost'), '120.00');
      await tester.pump();
      expect(find.textContaining('1,680.00'), findsNWidgets(2), reason: 'at the line and in the sum');
      expect(tester.takeException(), isNull);
      await _confirm(tester);
      final line = shop.lines.single;
      expect((line.itemId, line.quantity, line.toLocationId, line.totalCostMinor), ('Chair', '14', 'MAIN', 168000));
      expect(find.text('1 item is now in stock.'), findsOneWidget);
      expect(find.text('Chair'), findsNothing);
      expect(find.text('Table'), findsOneWidget);

      await _open(tester, shop, size: size, page: const StockValueScreen());
      expect(
        find.descendant(of: find.byKey(const ValueKey('stock-value-total')), matching: find.textContaining('1,680.00'), matchRoot: true),
        findsAny,
      );
    });
  }

  testWidgets('a cost left empty is not known: it is said, counted apart, and never sent as 0', (tester) async {
    final shop = _Shop(['Chair', 'Table']);
    await _open(tester, shop);
    await tester.enterText(_field('stock-opening-1-quantity'), '3');
    await tester.pump();
    expect(find.text('Cost not known'), findsOneWidget);
    expect(find.text('1 of them without a known cost'), findsOneWidget);
    expect(find.byKey(const ValueKey('stock-opening-value')), findsNothing);
    await _confirm(tester);
    expect(shop.lines.single.totalCostMinor, isNull);
  });

  testWidgets('an item with a movement is not listed, and with nothing left the page says so', (tester) async {
    await _open(tester, _Shop(['Chair', 'Table'], moved: {'Chair'}));
    expect(find.text('Table'), findsOneWidget);
    expect(find.text('Chair'), findsNothing);
    await _open(tester, _Shop(['Lamp'], moved: {'Lamp'}));
    expect(find.byKey(const ValueKey('stock-opening-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('stock-opening-confirm')), findsNothing);
  });

  testWidgets('a line with a quantity and no place is named, and nothing is sent', (tester) async {
    final shop = _Shop(['Chair', 'Table'], places: ['CELLAR', 'SHOP']);
    await _open(tester, shop);
    await tester.enterText(_field('stock-opening-1-quantity'), '14');
    await _confirm(tester);
    expect(shop.arrived, isEmpty);
    expect(find.text('Chair: Choose a place.'), findsOneWidget);
    expect(find.text('Choose a place.'), findsOneWidget);
    expect(find.text('1 item entered'), findsOneWidget, reason: 'what lacks a place is entered all the same');
  });

  testWidgets('an item kept by lot or by expiry date asks for them in its line, and sends them', (tester) async {
    final shop = _Shop(['Milk', 'Wine'], tracking: {'Milk': 'expiry', 'Wine': 'lot'});
    await _open(tester, shop);
    expect(find.byKey(const ValueKey('stock-opening-2-expiry')), findsNothing);
    await tester.enterText(_field('stock-opening-1-quantity'), '6');
    await tester.enterText(_field('stock-opening-2-quantity'), '2');
    await _confirm(tester);
    expect(find.text('Milk: Enter the lot code.'), findsOneWidget);
    expect(find.text('Wine: Enter the lot code.'), findsOneWidget);

    await tester.enterText(_field('stock-opening-1-lot'), 'M-7');
    await tester.enterText(_field('stock-opening-2-lot'), 'W-3');
    await _confirm(tester);
    expect(shop.arrived, isEmpty, reason: 'the milk has no expiry date yet');
    expect(find.textContaining('Milk: '), findsOneWidget);
    expect(find.textContaining('Wine: '), findsNothing);

    final date = _field('stock-opening-1-expiry');
    final locale = appFormatOf(tester.element(date)).locale;
    await tester.enterText(date, formatDateInput(DateTime(2027, 1, 31), locale: locale));
    await tester.pump();
    await _confirm(tester);
    expect(
      [for (final l in shop.lines) (l.itemId, l.quantity, l.lotCode, l.expiresOn)],
      [('Milk', '6', 'M-7', '2027-01-31'), ('Wine', '2', 'W-3', null)],
    );
  });

  testWidgets('an item with a tag on each piece has as many as tags were read, each tag once', (tester) async {
    final shop = _Shop(['Chair', 'Table'], tagged: {'Chair'});
    await _open(tester, shop);
    expect(find.byKey(const ValueKey('stock-opening-1-quantity')), findsNothing);
    expect(find.byKey(const ValueKey('stock-opening-2-quantity')), findsOneWidget);
    for (final tag in ['e2 00:01', 'E2-0002', 'E20001']) {
      await tester.enterText(_field('putaway-1-tag'), tag);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }
    expect(tester.widget<Text>(find.byKey(const ValueKey('stock-opening-1-pieces'))).data, '2 pieces read');
    await tester.enterText(_field('stock-opening-1-cost'), '15');
    await _confirm(tester);
    final line = shop.lines.single;
    expect((line.itemId, line.quantity, line.totalCostMinor), ('Chair', '2', 3000));
    expect(line.tags, ['E20001', 'E20002']);
  });

  testWidgets('at the desk Tab goes through a line and on to the next', (tester) async {
    await _open(tester, _Shop(['Chair', 'Table'], places: ['CELLAR', 'SHOP']), size: _desk);
    bool at(String key) => tester.widget<EditableText>(_field(key)).focusNode.hasFocus;
    Future<void> tab() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }

    await tester.tap(_field('stock-opening-1-quantity'));
    await tester.pump();
    await tab();
    expect(at('stock-opening-1-cost'), isTrue);
    await tab();
    expect(at('stock-opening-1-cost') || at('stock-opening-2-quantity'), isFalse, reason: 'the place of the next line');
    await tab();
    expect(at('stock-opening-2-quantity'), isTrue);
  });

  testWidgets('without a place the page says to add one', (tester) async {
    await _open(tester, _Shop(['Chair'], places: const []));
    expect(find.text('First say where your goods stand: add a place.'), findsOneWidget);
    expect(find.text('Add a place'), findsOneWidget);
  });

  testWidgets('201 items go in two requests; the second refused, the first stays booked and is not sent again', (
    tester,
  ) async {
    final shop = _Shop([for (var i = 1; i <= 201; i++) 'Item $i'])
      ..refusals.addAll([null, const StockConfigRefused('lines[0].quantity', StockRefusal.quantityInvalid)]);
    await _open(tester, shop);
    await _oneOfEach(tester, 201);
    expect(find.text('201 items entered'), findsOneWidget);
    await _confirm(tester);
    expect([for (final r in shop.arrived) r.lines.length], [200, 1]);
    expect(find.text('200 items are now in stock.'), findsOneWidget);
    expect(find.text('1 item was not booked and is still here.'), findsOneWidget);
    expect(find.textContaining('Item 201: '), findsOneWidget);

    await _confirm(tester);
    expect(shop.arrived.last.lines.single.itemId, 'Item 201');
    expect(shop.arrived, hasLength(3));
    expect({for (final l in shop.lines) l.itemId}, hasLength(201));
    expect(shop.lines, hasLength(201));
  });

  testWidgets('a lost answer: the line stays as it was sent, and the same request goes again', (tester) async {
    final shop = _Shop(['Chair', 'Table'])..lostAnswers = 1;
    await _open(tester, shop);
    await tester.enterText(_field('stock-opening-1-quantity'), '14');
    await _confirm(tester);
    expect(find.textContaining('1 item may already be booked.'), findsOneWidget);
    expect(
      tester.widget<EditableText>(_field('stock-opening-1-quantity')).readOnly ||
          !tester
              .widget<TextField>(
                find.descendant(
                  of: find.byKey(const ValueKey('stock-opening-1-quantity')),
                  matching: find.byType(TextField),
                ),
              )
              .enabled!,
      isTrue,
    );
    await _confirm(tester);
    expect(shop.arrived, hasLength(2));
    expect(shop.arrived.first.id, shop.arrived.last.id);
    expect(shop.lines, hasLength(1));
    expect(find.text('1 item is now in stock.'), findsOneWidget);
  });

  testWidgets('leaving with something typed asks first, and with nothing typed it does not', (tester) async {
    await _open(tester, _Shop(['Chair']));
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('Keep editing'), findsNothing);
    await tester.enterText(_field('stock-opening-1-quantity'), '14');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('Keep editing'), findsOneWidget);
  });

  testWidgets('the address with an item opens at it', (tester) async {
    expect(Routes.stockOpeningAt('Table'), '/stock/opening?item=Table');
    await _open(tester, _Shop(['Chair', 'Table']), page: const StockOpeningPage(itemId: 'Table'));
    expect(tester.getTopLeft(find.text('Table')).dy, lessThan(tester.getTopLeft(find.text('Chair')).dy));
    expect(tester.widget<EditableText>(_field('stock-opening-1-quantity')).focusNode.hasFocus, isTrue);
  });

  test('the address refuses a person who lacks one of the two rights', () {
    const manage = WorkspacePermission.manageStock;
    const approve = WorkspacePermission.approveStockAdjustments;
    expect(mayOpen(Routes.stockOpening, {manage, approve}), isTrue);
    expect(mayOpen(Routes.stockOpening, {manage}), isFalse);
    expect(mayOpen(Routes.stockOpening, {approve}), isFalse);
    expect(mayOpen(Routes.stockOpening, const {}), isFalse);
  });

  testWidgets('in the Demo the owner enters 14 of an item at 120.00, and the stock is worth 1,680.00 more', (
    tester,
  ) async {
    final fixture = DemoFixture.build();
    await pumpApp(tester, const StockOpeningPage(), size: _phone, overrides: demoOverrides(fixture));
    await _settle(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(StockOpeningPage)));
    Future<int> worth() async =>
        (await container.read(stockTraceReaderProvider).valuation(container.read(currentWorkspaceProvider).value!.id))
            .knownTotalMinor;
    final before = await worth();
    await tester.enterText(_field('stock-opening-2-quantity'), '14');
    await tester.enterText(_field('stock-opening-2-cost'), '120');
    await tester.pump();
    if (find.byKey(const ValueKey('stock-opening-2-place')).evaluate().isNotEmpty) {
      await tester.ensureVisible(find.byKey(const ValueKey('stock-opening-2-place')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('stock-opening-2-place')));
      await _settle(tester);
      await tester.tap(find.textContaining('MAIN').last);
      await _settle(tester);
    }
    await _confirm(tester);
    expect(await worth() - before, 168000);
  });
}
