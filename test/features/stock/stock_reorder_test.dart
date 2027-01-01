// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4294 (G8, client) -- the Reorder page as a person uses it, at a phone and a desk width: what is
// low, per site; what to order from whom, in the purchase unit; the items with no supplier chosen;
// a DRAFT order made once per request, only by whoever may manage purchases; and a list that could
// not be read says so, never "nothing is low".
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart' show StockConfigFailure, StockConfigRefused, StockRefusal, StockSaved;
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/presentation/stock_reorder_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// [text] of the beans, as the page says it.
String _kg(String text) => _en.stockQuantityWithUnit(text, 'kg');

/// The figures of an item with nothing on its way and nothing promised, unless named.
StockOutlook _outlook({String onOrder = '0', String inDrafts = '0', String promised = '0', int unread = 0, bool allPlaces = false}) =>
    StockOutlook(onOrder: _q(onOrder), inDrafts: _q(inDrafts), promised: _q(promised), unread: unread, allPlaces: allPlaces);

class _Reorder implements StockReorder {
  /// The figures of the beans, and how many lines of a draft find no price.
  StockOutlook beans = _outlook();
  int withoutPrice = 0;

  /// The beans are on their way: nothing is left to order of them.
  bool beansCovered = false;
  final saved = <({Map<String, Object?> point, String? id, int? rev, String request})>[];
  StockConfigFailure? failSave;
  final points_ = <StockReorderPoint>[
    StockReorderPoint(
      id: 'pt-beans', revision: 3, itemId: 'demo-item-beans', siteId: 'demo-place-main', active: true,
      reorderPoint: ExactQuantity.parse('20'), reorderQuantity: ExactQuantity.parse('25'),
    ),
    StockReorderPoint(
      id: 'pt-syrup', revision: 1, itemId: 'demo-item-syrup', siteId: 'demo-place-main', active: false,
      reorderPoint: ExactQuantity.parse('5'), targetQuantity: ExactQuantity.parse('20'),
    ),
  ];

  @override
  Future<List<StockReorderPoint>> points(String workspaceId) async {
    if (failReads) throw StateError('unreachable');
    return points_;
  }

  @override
  Future<StockSaved> savePoint(
    String workspaceId, {
    required StockReorderPointDraft point,
    required String requestId,
    String? pointId,
    int? expectedRevision,
  }) async {
    if (failSave case final StockConfigFailure e) throw e;
    saved.add((point: point.toJson(), id: pointId, rev: expectedRevision, request: requestId));
    return (id: pointId ?? 'pt-new', revision: (expectedRevision ?? 0) + 1, replayed: false);
  }

  bool failReads = false;
  StockConfigFailure? failDraft;
  final drafts = <({String supplier, List<String> items, String request})>[];

  @override
  Future<List<StockLowRow>> low(String workspaceId, {String? siteId}) async {
    if (failReads) throw StateError('unreachable');
    return [
      StockLowRow(
        pointId: 'p-beans', itemId: 'i-beans', itemName: 'Coffee beans', unit: 'kg', siteId: 's-main', siteCode: 'MAIN',
        onHand: ExactQuantity.parse('12.5'), reorderPoint: ExactQuantity.parse('20'), proposed: ExactQuantity.parse('25'),
        outlook: beans,
      ),
      StockLowRow(
        pointId: 'p-syrup', itemId: 'i-syrup', itemName: 'Syrup', unit: 'l', siteId: 's-main', siteCode: 'MAIN',
        onHand: ExactQuantity.parse('1'), reorderPoint: ExactQuantity.parse('5'), proposed: ExactQuantity.parse('19'),
        outlook: _outlook(),
      ),
    ];
  }

  @override
  Future<ReplenishmentList> replenishment(String workspaceId, {String? siteId}) async {
    if (failReads) throw StateError('unreachable');
    return ReplenishmentList(
      onItsWay: [
        if (beansCovered)
          ReplenishmentOnItsWay(pointId: 'p-beans', itemName: 'Coffee beans', siteCode: 'MAIN', unit: 'kg', onHand: _q('4'), outlook: beans),
      ],
      groups: [
        if (!beansCovered) ReplenishmentGroup(
          supplierId: 'sup-1',
          supplierName: 'Café Import',
          lines: [
            ReplenishmentLine(
              pointId: 'p-beans', itemId: 'i-beans', itemName: 'Coffee beans', siteCode: 'MAIN',
              articleRef: 'BEANS-5KG', unit: 'bag', quantity: ExactQuantity.parse('5'),
            ),
          ],
        ),
      ],
      noSupplier: [
        ReplenishmentGap(
          itemId: 'i-syrup', itemName: 'Syrup', siteCode: 'MAIN', unit: 'l', quantity: ExactQuantity.parse('19'),
        ),
      ],
    );
  }

  @override
  Future<ReplenishmentDraft> createDraft(
    String workspaceId, {
    required String supplierId,
    required List<ReplenishmentLine> lines,
    required String requestId,
  }) async {
    if (failDraft case final StockConfigFailure e) throw e;
    drafts.add((supplier: supplierId, items: [for (final l in lines) l.itemId], request: requestId));
    return (orderId: 'o-1', number: 'DRAFT-7', withoutPrice: withoutPrice);
  }
}

Future<void> _open(WidgetTester tester, _Reorder reorder, Size size, {Set<WorkspacePermission>? held, Locale? locale}) async {
  final config = DemoStockConfigCommands('ws-1');
  await pumpApp(
    tester,
    const StockReorderScreen(),
    size: size,
    locale: locale,
    overrides: [
      // a test that names a language also formats in it (the member's format locale)
      ...standardTestOverrides(pinFormats: locale == null),
      if (locale != null) ...[
        appFormatProvider.overrideWithValue(AppFormat(locale: locale.languageCode == 'de' ? 'de_DE' : 'en_US', currencyCode: 'EUR')),
        personalFormatProvider.overrideWithValue(AppFormat(locale: locale.languageCode == 'de' ? 'de_DE' : 'en_US', currencyCode: 'EUR')),
      ],
      stockReorderProvider.overrideWithValue(reorder),
      stockConfigCommandsProvider.overrideWithValue(config),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(DemoStockLedger('ws-1', config))),
      myPermissionsProvider.overrideWithValue(
        held ?? {WorkspacePermission.viewStock, WorkspacePermission.managePurchases, WorkspacePermission.manageStock},
      ),
    ],
  );
  await _settle(tester);
}

/// The page is a lazy list: scroll until [target] is built and on screen.
Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 300, scrollable: find.byType(Scrollable).first);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('#4608 at the desk what asks for something stands beside the reorder points; on a phone they follow each other', (tester) async {
        await _open(tester, _Reorder(), size);
        Offset at(String panel) => tester.getTopLeft(find.byKey(ValueKey('stock-reorder-panel-$panel')));
        final (low, order, points) = (at('low'), at('order'), at('points'));
        expect(order.dx, low.dx, reason: 'what to order is under what is low');
        expect(order.dy, greaterThan(low.dy));
        if (size.width > 840) {
          expect(points.dy, low.dy, reason: 'the reorder points start on the line of what is low');
          expect(points.dx, greaterThan(low.dx));
        } else {
          expect(points.dx, low.dx);
          expect(points.dy, greaterThan(order.dy), reason: 'one column: the points come last');
        }
        expect(
          find.descendant(of: find.byKey(const ValueKey('stock-reorder-panel-points')), matching: find.byKey(const ValueKey('stock-point-add'))),
          findsOneWidget,
          reason: 'a point is added from the block of the points',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('the low items show their site, what is on hand and the reorder point', (tester) async {
        await _open(tester, _Reorder(), size);
        final beans = tester.widget<ListTile>(find.byKey(const ValueKey('stock-low-p-beans')));
        expect(
          (beans.subtitle! as Text).data,
          '${_en.stockReorderLowRow('MAIN', _en.stockQuantityWithUnit('20', 'kg'))}\n'
          '${_en.stockReorderFigures(_kg('12.5'), _kg('0'), _kg('0'))}',
        );
        expect(find.byKey(const ValueKey('stock-low-p-syrup')), findsOneWidget);
      });

      testWidgets('a low item says what is on order, promised, in drafts and not counted; for all places when it has several points',
          (tester) async {
        final reorder = _Reorder()..beans = _outlook(onOrder: '16', promised: '3', inDrafts: '5', unread: 2);
        await _open(tester, reorder, size);
        String said() => (tester.widget<ListTile>(find.byKey(const ValueKey('stock-low-p-beans'))).subtitle! as Text).data!;
        final held = _en.stockQuantityWithUnit('12.5', 'kg');
        expect(said().split('\n').skip(1), [
          _en.stockReorderFigures(held, _kg('16'), _kg('3')),
          _en.stockReorderInDrafts(_en.stockQuantityWithUnit('5', 'kg')),
          _en.stockReorderUnread(2),
        ]);
        reorder.beans = _outlook(onOrder: '16', promised: '3', allPlaces: true);
        await tester.tap(find.byKey(const ValueKey('stock-reorder-reload')));
        await _settle(tester);
        expect(said().split('\n').last, _en.stockReorderFiguresAllPlaces(held, _kg('16'), _kg('3')));
      });

      testWidgets('what an order already brings says "On its way" in place of the button', (tester) async {
        await _open(tester, _Reorder()..beansCovered = true..beans = _outlook(onOrder: '16'), size);
        final row = find.byKey(const ValueKey('stock-on-its-way-p-beans'));
        await _reveal(tester, row);
        expect(find.descendant(of: row, matching: find.text(_en.stockReorderOnItsWay)), findsOneWidget);
        expect(find.descendant(of: row, matching: find.textContaining(_en.stockReorderFigures(_kg('4'), _kg('16'), _kg('0')))), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-order-draft-sup-1')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a draft whose lines found no price says how many and links to it; a priced one says nothing', (tester) async {
        final reorder = _Reorder()..withoutPrice = 2;
        await _open(tester, reorder, size);
        final (button, note, link) = (
          find.byKey(const ValueKey('stock-order-draft-sup-1')),
          find.byKey(const ValueKey('stock-order-unpriced-sup-1')),
          find.byKey(const ValueKey('stock-order-open-draft-sup-1')),
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await _settle(tester);
        expect(tester.widget<Text>(note).data, _en.stockReorderWithoutPrice(2));
        expect(link, findsOneWidget);
        reorder.withoutPrice = 0;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await _settle(tester);
        expect(note, findsNothing);
        expect(link, findsNothing);
      });

      testWidgets('what to order is grouped by supplier, in the purchase unit, and the item with no supplier chosen is told',
          (tester) async {
        await _open(tester, _Reorder(), size);
        expect(find.text('Café Import'), findsOneWidget);
        expect(
          find.text(_en.stockReorderGroupLine('Coffee beans', _en.stockQuantityWithUnit('5', 'bag'), 'MAIN')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('stock-reorder-no-supplier')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-gap-i-syrup-MAIN')), findsOneWidget);
      });

      testWidgets('a draft order is made from a group, once per request, and nothing is said to be sent', (tester) async {
        final reorder = _Reorder();
        await _open(tester, reorder, size);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await tester.tap(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await _settle(tester);
        expect(reorder.drafts.single.supplier, 'sup-1');
        expect(reorder.drafts.single.items, ['i-beans']);
        expect(reorder.drafts.single.request, isNotEmpty);
        expect(find.text(_en.stockReorderDraftCreated('DRAFT-7')), findsOneWidget);
      });

      testWidgets('a draft asked again later is a new request; a retry after a refusal is the same one', (tester) async {
        final reorder = _Reorder();
        await _open(tester, reorder, size);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await tester.tap(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await _settle(tester);
        expect(reorder.drafts.length, 2);
        expect(reorder.drafts[0].request, isNot(reorder.drafts[1].request), reason: 'a draft made renews the request');
        reorder.failDraft = const StockConfigRefused('lines[0]', StockRefusal.mappingUnknown);
        await tester.tap(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await _settle(tester);
        reorder.failDraft = null;
        await tester.tap(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await _settle(tester);
        expect(reorder.drafts.length, 3);
        expect(reorder.drafts[2].request, isNot(reorder.drafts[1].request));
      });

      testWidgets('a refused draft says why and makes nothing', (tester) async {
        final reorder = _Reorder()..failDraft = const StockConfigRefused('lines[0]', StockRefusal.mappingUnknown);
        await _open(tester, reorder, size);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await tester.tap(find.byKey(const ValueKey('stock-order-draft-sup-1')));
        await _settle(tester);
        expect(reorder.drafts, isEmpty);
        expect(find.text(_en.stockReasonMappingUnknown), findsOneWidget);
      });

      testWidgets('the reorder points are listed with their rule; a reader who may not manage the stock cannot add or edit', (tester) async {
        await _open(tester, _Reorder(), size, held: {WorkspacePermission.viewStock});
        await _reveal(tester, find.byKey(const ValueKey('stock-point-pt-beans')));
        expect(find.byKey(const ValueKey('stock-point-pt-beans')), findsOneWidget);
        final syrup = tester.widget<ListTile>(find.byKey(const ValueKey('stock-point-pt-syrup')));
        expect((syrup.subtitle! as Text).data, contains(_en.stockReorderRuleTarget(_en.stockQuantityWithUnit('20', 'l'))));
        expect((syrup.subtitle! as Text).data, contains(_en.stockReorderPointInactive));
        expect(find.byKey(const ValueKey('stock-point-add')), findsNothing);
      });

      // #4425 -- a level typed with the member's decimal separator: 15,5 in German and 15.5 in English save the same
      for (final (code, typed, saved) in [('de', '15,5', '15.5'), ('en', '15.5', '15.5'), ('de', '1.234,5', '1234.5'), ('en', '1,234.5', '1234.5')]) {
        testWidgets('a level typed $typed in $code is saved as $saved', (tester) async {
          final reorder = _Reorder();
          await _open(tester, reorder, size, locale: Locale(code));
          await _reveal(tester, find.byKey(const ValueKey('stock-point-pt-beans')));
          await tester.tap(find.byKey(const ValueKey('stock-point-pt-beans')));
          await _settle(tester);
          await tester.enterText(find.byKey(const ValueKey('stock-point-level')), typed);
          await tester.tap(find.byKey(const ValueKey('stock-point-save')));
          await _settle(tester);
          expect(reorder.saved.single.point['reorder_point'], saved);
        });
      }

      testWidgets('a point is changed at the revision read; its item and site are fixed', (tester) async {
        final reorder = _Reorder();
        await _open(tester, reorder, size);
        await _reveal(tester, find.byKey(const ValueKey('stock-point-pt-beans')));
        await tester.tap(find.byKey(const ValueKey('stock-point-pt-beans')));
        await _settle(tester);
        expect(tester.widget<AppDropdownField<String>>(find.byKey(const ValueKey('stock-point-item'))).onChanged, isNull,
            reason: 'the item is fixed once the point exists');
        await tester.enterText(find.byKey(const ValueKey('stock-point-level')), '15,5');
        await tester.tap(find.byKey(const ValueKey('stock-point-save')));
        await _settle(tester);
        final save = reorder.saved.single;
        expect((save.id, save.rev), ('pt-beans', 3), reason: 'the revision that was read');
        expect(save.point['reorder_point'], '15.5', reason: 'a decimal comma is read as the server reads it');
        expect(save.point['reorder_quantity'], '25');
        expect(save.point.containsKey('item_id'), isFalse);
      });

      testWidgets('a new point names its item and site; a mistake is said under its field and nothing is sent', (tester) async {
        final reorder = _Reorder();
        await _open(tester, reorder, size);
        await _reveal(tester, find.byKey(const ValueKey('stock-point-add')));
        await tester.tap(find.byKey(const ValueKey('stock-point-add')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-point-save')));
        await _settle(tester);
        expect(reorder.saved, isEmpty, reason: 'no item, no site, no level: nothing is sent');
        // #4402 -- a missing choice is the app's own check, in words of its own
        expect(find.text(_en.stockRequiredItem), findsOneWidget);
        expect(find.text(_en.stockRequiredSite), findsOneWidget);
        expect(find.text(_en.stockReasonQuantityInvalid), findsOneWidget);
      });

      testWidgets('a level to order up to that is not above the point is refused before it is sent', (tester) async {
        final reorder = _Reorder();
        await _open(tester, reorder, size);
        await _reveal(tester, find.byKey(const ValueKey('stock-point-pt-beans')));
        await tester.tap(find.byKey(const ValueKey('stock-point-pt-beans')));
        await _settle(tester);
        await tester.tap(find.text(_en.stockReorderPointModeTarget));
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('stock-point-value')), '10');
        await tester.tap(find.byKey(const ValueKey('stock-point-save')));
        await _settle(tester);
        expect(reorder.saved, isEmpty);
        expect(find.text(_en.stockReasonTargetBelowPoint), findsOneWidget);
      });

      testWidgets('a refusal of the server is said under the sheet and the sheet stays', (tester) async {
        final reorder = _Reorder()..failSave = const StockConfigRefused('item_id', StockRefusal.pointTwice);
        await _open(tester, reorder, size);
        await _reveal(tester, find.byKey(const ValueKey('stock-point-pt-beans')));
        await tester.tap(find.byKey(const ValueKey('stock-point-pt-beans')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-point-save')));
        await _settle(tester);
        expect(find.text(_en.stockReasonPointTwice), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-point-save')), findsOneWidget);
      });

      testWidgets('a reader who may not buy sees the lists and no draft button', (tester) async {
        await _open(tester, _Reorder(), size, held: {WorkspacePermission.viewStock});
        expect(find.byKey(const ValueKey('stock-low-p-beans')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-order-draft-sup-1')), findsNothing);
      });

      testWidgets('a list that could not be read says so, with a retry, never "nothing is low"', (tester) async {
        final reorder = _Reorder()..failReads = true;
        await _open(tester, reorder, size);
        expect(find.byKey(const ValueKey('stock-reorder-low-failed')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-reorder-order-failed')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-reorder-low-empty')), findsNothing);
        reorder.failReads = false;
        await tester.tap(find.byKey(const ValueKey('stock-reorder-low-retry')));
        await _settle(tester);
        expect(find.byKey(const ValueKey('stock-low-p-beans')), findsOneWidget);
      });
    });
  }
}
