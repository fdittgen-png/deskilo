// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On the Reorder page every quantity stands with its unit, so what is on hand, on order, promised and to be ordered is never
// compared by eye across units. The three figures of an item are in the unit its stock is counted in. A line of what to order
// is in the unit it is bought in; where that is another one, what the stock lacks stands beside it in the stock's unit.
// Checked in the five languages at a phone and at a desk width.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_reorder.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart' show StockUnitDraft;
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/presentation/stock_reorder_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The figures of a row as the server sends them, all in the unit of the item's stock.
const _figures = {'on_hand': '12.5', 'on_order': '6', 'in_drafts': '0', 'promised': '3.5', 'unread': 0, 'all_places': false};

Map<String, Object?> _low(String id, String unit, {bool allPlaces = false}) => {
  'point_id': 'p-$id', 'item_id': id, 'item_name': id, 'unit': unit, 'site_id': 's', 'site_code': 'MAIN', 'reorder_point': '20',
  'proposed': '25', ..._figures, 'all_places': allPlaces,
};

Map<String, Object?> _line(String id, {required String buys, required String quantity}) => {
  'point_id': 'p-$id', 'item_id': id, 'item_name': id, 'site_id': 's', 'site_code': 'MAIN', 'article_ref': 'A-$id',
  'purchase_unit': buys, 'quantity': quantity, 'inventory_quantity': '25', ..._figures,
};

/// Beans counted in kilograms and bought in crates, tea bought as it is counted, and mugs counted in pieces of whose crates
/// nothing says how many they hold.
class _Answers extends DemoStockReorder {
  _Answers(DemoStockLedger ledger, DemoStockConfigCommands config) : super('ws-1', ledger, config);

  @override
  Future<List<StockLowRow>> low(String workspaceId, {String? siteId}) async => [
    StockLowRow.fromJson(_low('Beans', 'kg')),
    StockLowRow.fromJson(_low('Tea', 'kg', allPlaces: true)),
    StockLowRow.fromJson(_low('Mugs', 'piece')),
  ];

  @override
  Future<ReplenishmentList> replenishment(String workspaceId, {String? siteId}) async => ReplenishmentList(
    groups: [
      ReplenishmentGroup(
        supplierId: 'sup',
        supplierName: 'Café Import',
        lines: [
          ReplenishmentLine.fromJson(_line('Beans', buys: 'crate', quantity: '3')),
          ReplenishmentLine.fromJson(_line('Tea', buys: 'kg', quantity: '25')),
          ReplenishmentLine.fromJson(_line('Mugs', buys: 'crate', quantity: '25')),
        ],
      ),
    ],
    noSupplier: const [],
  );
}

/// The Demo's items, each with a crate of ten of its stock unit.
class _CratesOfTen extends DemoStockConfigCommands {
  _CratesOfTen(super.workspaceId);

  @override
  List<StockUnitDraft> unitsOf(String itemId) => const [StockUnitDraft(unit: 'crate', factorNum: 10, factorDen: 1)];
}

/// The Demo's proposals with every article bought in [unit] (null: in the unit of its stock).
class _BoughtIn extends DemoStockReorder {
  _BoughtIn(this.unit, DemoStockLedger ledger, DemoStockConfigCommands config) : super('ws-1', ledger, config);

  final String? unit;

  @override
  Future<List<DemoArticle>> articles() async => [
    for (final a in await super.articles())
      (
        id: a.id, itemId: a.itemId, variantId: a.variantId, supplierId: a.supplierId, supplierName: a.supplierName, ref: a.ref,
        unit: unit ?? a.unit, inStockUnit: unit == null, priceCents: a.priceCents, currency: a.currency, minimum: a.minimum,
        multiple: a.multiple, leadDays: a.leadDays,
      ),
  ];
}

/// 12.5, 6 and 3.5 kilograms; 25 pieces.
const _said = {
  'en': (kg: ['12.5 kg', '6 kg', '3.5 kg', '25 kg'], pieces: ['12.5 pieces', '6 pieces', '3.5 pieces', '25 pieces']),
  'de': (kg: ['12,5 kg', '6 kg', '3,5 kg', '25 kg'], pieces: ['12,5 Stück', '6 Stück', '3,5 Stück', '25 Stück']),
  'fr': (kg: ['12,5 kg', '6 kg', '3,5 kg', '25 kg'], pieces: ['12,5 pièces', '6 pièces', '3,5 pièces', '25 pièces']),
  'es': (kg: ['12,5 kg', '6 kg', '3,5 kg', '25 kg'], pieces: ['12,5 piezas', '6 piezas', '3,5 piezas', '25 piezas']),
  'it': (kg: ['12,5 kg', '6 kg', '3,5 kg', '25 kg'], pieces: ['12,5 pezzi', '6 pezzi', '3,5 pezzi', '25 pezzi']),
};

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final MapEntry(key: language, value: (:kg, :pieces)) in _said.entries) {
      testWidgets('the Reorder page at ${size.width.toInt()} px in $language', (tester) async {
        final config = DemoStockConfigCommands('ws-1');
        final ledger = DemoStockLedger('ws-1', config);
        final format = AppFormat(locale: language, currencyCode: 'EUR');
        await pumpApp(
          tester,
          const StockReorderScreen(),
          size: size,
          locale: Locale(language),
          overrides: [
            ...standardTestOverrides(pinFormats: false),
            appFormatProvider.overrideWithValue(format),
            personalFormatProvider.overrideWithValue(format),
            stockReorderProvider.overrideWithValue(_Answers(ledger, config)),
            stockConfigCommandsProvider.overrideWithValue(config),
            stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
            myPermissionsProvider.overrideWithValue({WorkspacePermission.viewStock, WorkspacePermission.managePurchases}),
          ],
        );
        await tester.pumpAndSettle();
        final l10n = lookupAppLocalizations(Locale(language));
        String plain(String text) => text.replaceAll(RegExp('[\u00a0\u202f]'), ' ');
        String low(String id) => plain((tester.widget<ListTile>(find.byKey(ValueKey('stock-low-p-$id'))).subtitle! as Text).data!);
        String line(String id) => plain(tester.widget<Text>(find.byKey(ValueKey('stock-order-line-p-$id'))).data!);

        expect(low('Beans'), contains(plain(l10n.stockReorderFigures(kg[0], kg[1], kg[2]))));
        expect(low('Tea'), contains(plain(l10n.stockReorderFiguresAllPlaces(kg[0], kg[1], kg[2]))));
        expect(low('Mugs'), contains(plain(l10n.stockReorderFigures(pieces[0], pieces[1], pieces[2]))));

        expect(line('Beans'), allOf(contains('3 '), contains(kg[3])), reason: 'crates, and what the stock lacks in kilograms');
        expect(line('Mugs'), allOf(contains('25 '), contains(pieces[3])), reason: 'no conversion: both, each with its unit');
        expect(kg[3].allMatches(line('Tea')), hasLength(1), reason: 'bought as it is counted: said once');
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('the Demo orders whole units of the article, for what the stock lacks', () async {
    Future<(String, String)> beansBoughtIn(String? unit) async {
      final config = _CratesOfTen('ws-1');
      final line = (await _BoughtIn(unit, DemoStockLedger('ws-1', config), config).replenishment('ws-1')).groups.single.lines.single;
      return (line.quantity.text, line.unit);
    }

    expect(await beansBoughtIn(null), ('25', 'kg'));
    expect(await beansBoughtIn('crate'), ('3', 'crate'), reason: '25 kg in crates of 10 kg: a part of a crate is a whole one');
    expect(await beansBoughtIn('bag'), ('25', 'bag'), reason: 'no conversion: left as it is, as the server does');
  });
}
