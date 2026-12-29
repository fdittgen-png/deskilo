// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the Demo takes goods made of other goods apart, over every level and rounded once: the one rule behind a sale, a
// return and the example a form shows before anything is saved.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show exactQuantityScale;

import '../../../features/stock/domain/item_composition.dart';
import '../../../features/stock/domain/unit_conversions.dart';
import 'demo_stock_domain.dart';

/// An exact fraction: quantities are taken apart over several levels and only then compared with the stock.
typedef DemoFraction = (BigInt num, BigInt den);

/// An item, or one of its variants.
typedef DemoGoods = (String itemId, String? variantId);

/// The millionths of a whole, in which a quantity counts.
final BigInt demoMillion = BigInt.from(10).pow(exactQuantityScale);

/// Takes goods apart into those the stock keeps.
class DemoItemParts {
  const DemoItemParts({required this.madeOf, required this.itemOf, required this.conversions});

  /// What goods are made of; null for ordinary ones.
  final List<CompositionPart>? Function(DemoGoods goods) madeOf;

  /// The settings of an item; null for one the business does not have.
  final StockItemConfig? Function(String itemId) itemOf;

  /// The general conversions of the business.
  final List<UnitConversion> Function() conversions;

  /// The millionths in [num] / [den], half up.
  static BigInt rounded(BigInt num, BigInt den) => (num * demoMillion * BigInt.two + den) ~/ (den * BigInt.two);

  /// What one [unit] of [item] is in its inventory unit; null without a conversion.
  ({int num, int den})? factor(StockItemConfig item, String unit) => unitFactor(
    from: unit.isEmpty ? item.inventoryUnit : unit,
    to: item.inventoryUnit,
    inventoryUnit: item.inventoryUnit,
    itemUnits: [...item.units, ...item.ownUnitDrafts],
    general: conversions(),
  );

  /// Adds to [out] the goods with stock in [quantity] of [goods]; answers the component whose unit has no conversion any
  /// more, else null.
  String? takeGoods(DemoGoods goods, DemoFraction quantity, Map<DemoGoods, DemoFraction> out) {
    final parts = madeOf(goods);
    if (parts != null) return takeParts(parts, quantity, out);
    final (n, d) = out[goods] ?? (BigInt.zero, BigInt.one);
    out[goods] = (n * quantity.$2 + quantity.$1 * d, d * quantity.$2);
    return null;
  }

  /// The same for [quantity] of something made of [parts], saved or not.
  String? takeParts(List<CompositionPart> parts, DemoFraction quantity, Map<DemoGoods, DemoFraction> out) {
    for (final p in parts) {
      final item = itemOf(p.itemId);
      final one = item == null ? null : factor(item, p.unit);
      if (one == null) return p.itemId;
      final each = (
        quantity.$1 * p.quantity.micro * BigInt.from(one.num) * (BigInt.from(100) * demoMillion + p.wastePercent.micro),
        quantity.$2 * demoMillion * BigInt.from(one.den) * BigInt.from(100) * demoMillion,
      );
      if (takeGoods((p.itemId, p.variantId), each, out) case final unread?) return unread;
    }
    return null;
  }
}
