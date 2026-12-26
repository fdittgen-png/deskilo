// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4471 -- the units a form of the money feature offers to PICK from for [workspaceId]: the business's units of measure that are
// not archived while the units feature is on, the six of before while it is off. The composition root (lib/app) wires them
// behind it (the money feature never imports the stock); with nothing wired none is offered.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/line_unit.dart';

final pickableUnitsProvider = Provider.family<List<LineUnit>, String>((ref, workspaceId) => const <LineUnit>[]);

/// One item of one business, ordered from [supplierId] (null: no supplier chosen yet).
typedef _ItemUnitsKey = ({String workspaceId, String itemId, String? supplierId});

/// #4479 -- what an order line of a stocked item offers: the units it converts from, and the one a new line starts in (the supplier's own
/// purchase unit for the item, else the item's default purchase unit, else its inventory unit).
class ItemOrderUnits {
  const ItemOrderUnits({required this.units, this.defaultUnit, this.saleUnit, this.inventoryUnit, this.packageUnits = const []});

  final List<LineUnit> units;

  /// #4516 -- the unit the item is counted in: what a conversion to another unit is stated in.
  final String? inventoryUnit;
  final String? defaultUnit;

  /// The units the item itself is packed in (a box of six): a code can stand on one of these, and on no unit that only the
  /// business's general conversions reach.
  final List<String> packageUnits;

  /// #4479 -- the unit a line that SELLS the item starts in: its default sale unit, else its inventory unit.
  final String? saleUnit;
}

/// #4479 -- the units an order line of a STOCKED item may be in and the one it starts in. Null when the item is not restricted (not stocked,
/// or nothing wired): the business's units then. The composition root wires it (the money feature never imports the stock).
final itemOrderUnitsProvider = FutureProvider.autoDispose.family<ItemOrderUnits?, _ItemUnitsKey>((ref, key) async => null, name: 'itemOrderUnitsProvider');

/// #4516 -- makes the conversion "1 [unit] = [factorNum]/[factorDen] of the item's own unit" an authored conversion of [itemId] (the stock's
/// own save of an item's units), so a line may be sold in [unit]. True when it was saved. The composition root wires it (the money feature
/// never imports the stock); with nothing wired a unit the item cannot convert to is not offered.
typedef ItemConversionSaver = Future<bool> Function({
  required String workspaceId,
  required String itemId,
  required String unit,
  required int factorNum,
  required int factorDen,
});

final itemConversionSaverProvider = Provider<ItemConversionSaver?>((ref) => null);
