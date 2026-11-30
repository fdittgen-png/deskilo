// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- the one rule of the units a line offers. (1) The cases of test/fixtures/unit_rule_cases.json, the ones the server's
// `unit_is_convertible` answers in supabase/tests/database/629_unit_rule_parity.sql: a unit the picker offers is accepted by the server, a
// unit it does not offer is refused. (2) The offer itself: a stocked item offers what it converts from and starts a sale in its sale
// unit and a purchase in its purchase unit; no item, or an item without stock management, offers the business's units, the built-in ones
// of a free line first and none twice.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/providers/line_unit_offer.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixture = jsonDecode(File('test/fixtures/unit_rule_cases.json').readAsStringSync()) as Map<String, Object?>;
  final extra = [
    for (final u in (fixture['units']! as List).cast<Map<String, Object?>>())
      WorkspaceUnit(code: u['code']! as String, dimension: UnitDimension.package, factorNum: 1, factorDen: 1),
  ];
  final units = [...builtInUnits, ...extra];
  final items = {for (final i in (fixture['items']! as List).cast<Map<String, Object?>>()) i['id']! as String: i};
  final business = [for (final u in units) LineUnit(code: u.code, label: u.label)];

  group('the cases the server answers too', () {
    for (final a in (fixture['asks']! as List).cast<Map<String, Object?>>()) {
      final item = items[a['item']]!;
      test('${a['item']} in ${a['unit']}: ${a['why']}', () {
        final stockable = item['stockable']! as bool;
        final own = [
          for (final u in (item['units']! as List).cast<Map<String, Object?>>())
            StockUnitDraft(unit: u['unit']! as String, factorNum: u['num']! as int, factorDen: u['den']! as int),
        ];
        final offer = stockable
            ? offerLineUnits(
                business: business,
                item: ItemOrderUnits(
                  units: [
                    for (final code in convertibleUnitCodes(inventoryUnit: item['inventory']! as String, itemUnits: own, units: units, general: builtInConversions))
                      LineUnit(code: code),
                  ],
                ),
                use: LineUnitUse.sell,
              )
            : offerLineUnits(business: business, use: LineUnitUse.sell);
        expect(offer.units.any((u) => u.code == a['unit']), a['accepted'], reason: '${a['why']}');
        expect(offer.restricted, stockable);
      });
    }
  });

  group('the offer', () {
    const piece = LineUnit(code: 'piece', label: 'Piece');
    const carton = LineUnit(code: 'carton', label: 'Carton');

    test('a stocked item offers its units and starts a sale in its sale unit, a purchase in its purchase unit', () {
      const item = ItemOrderUnits(units: [piece, carton], defaultUnit: 'carton', saleUnit: 'piece', inventoryUnit: 'piece');
      final sell = offerLineUnits(business: business, item: item, use: LineUnitUse.sell);
      expect(sell.units.map((u) => u.code), ['piece', 'carton']);
      expect(sell.startUnit, 'piece');
      expect(sell.inventoryUnit, 'piece');
      expect(offerLineUnits(business: business, item: item, use: LineUnitUse.buy).startUnit, 'carton');
      expect(offerLineUnits(business: business, item: item, use: LineUnitUse.receive).startUnit, 'carton');
    });

    test('no item offers the business\'s units, the built-in ones of a free line first and none twice', () {
      final offer = offerLineUnits(
        business: const [piece, carton],
        builtIn: const [LineUnit(code: 'hour', unEceCode: 'HUR'), LineUnit(code: 'piece', unEceCode: 'C62')],
        use: LineUnitUse.sell,
      );
      expect(offer.units.map((u) => u.code), ['hour', 'piece', 'carton']);
      expect(offer.units[1].unEceCode, 'C62', reason: 'the built-in one is the one kept');
      expect((offer.restricted, offer.startUnit, offer.inventoryUnit), (false, null, null));
    });
  });
}
