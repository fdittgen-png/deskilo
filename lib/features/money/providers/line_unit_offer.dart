// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- the one rule of the units a line offers, for every line of the money feature (a sale, a purchase, a receipt, an engagement):
// a line of a STOCKED item offers the units that item converts from (its sale, purchase and inventory units and every unit with a
// conversion to them, as the server's `unit_factor` counts them), so a unit offered is never refused at invoicing; a line with no item, or
// an item without stock management, offers the business's units. The offer is read through [lineUnitOfferProvider]; nothing else of the
// money feature reads the units providers (test/lint/line_unit_picker_only_test.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../domain/line_unit.dart';
import 'pickable_units_provider.dart';

/// What the line is for: it decides the unit a new line starts in.
enum LineUnitUse { sell, buy, receive }

/// What a line offers for its item.
/// [addable]: the business's units the item does not convert from yet (a conversion may be added for one of them).
typedef LineUnitOffer = ({List<LineUnit> units, String? startUnit, String? inventoryUnit, bool restricted, bool loading, List<LineUnit> addable});

/// The rule, over what was read: [item] is what the stock answers for the item (null: no item, or one without stock management),
/// [business] the business's units and [builtIn] the units a free line always offers.
@visibleForTesting
LineUnitOffer offerLineUnits({
  required List<LineUnit> business,
  List<LineUnit> builtIn = const [],
  ItemOrderUnits? item,
  required LineUnitUse use,
}) {
  if (item != null) {
    return (
      units: item.units,
      startUnit: switch (use) {
        LineUnitUse.sell => item.saleUnit,
        LineUnitUse.buy || LineUnitUse.receive => item.defaultUnit,
      },
      inventoryUnit: item.inventoryUnit,
      restricted: true,
      loading: false,
      addable: [
        for (final u in business)
          if (!item.units.any((o) => o.code == u.code)) u,
      ],
    );
  }
  final seen = <String>{};
  return (
    units: [
      for (final u in [...builtIn, ...business])
        if (seen.add(u.code)) u,
    ],
    startUnit: null,
    inventoryUnit: null,
    restricted: false,
    loading: false,
    addable: const <LineUnit>[],
  );
}

/// One line of one business, for [use], of [itemId] (null: no item) bought from [supplierId] (null: none chosen).
typedef _OfferKey = ({String workspaceId, String? itemId, String? supplierId, LineUnitUse use, List<LineUnit> builtIn});

final lineUnitOfferProvider = Provider.autoDispose.family<LineUnitOffer, _OfferKey>((ref, key) {
  final business = ref.watch(pickableUnitsProvider(key.workspaceId));
  final id = key.itemId;
  if (id == null) return offerLineUnits(business: business, builtIn: key.builtIn, use: key.use);
  final read = ref.watch(itemOrderUnitsProvider((workspaceId: key.workspaceId, itemId: id, supplierId: key.supplierId)));
  if (read.isLoading && !read.hasValue) {
    return (units: const <LineUnit>[], startUnit: null, inventoryUnit: null, restricted: true, loading: true, addable: const <LineUnit>[]);
  }
  return offerLineUnits(business: business, builtIn: key.builtIn, item: read.value, use: key.use);
});

/// The units an item converts from are read again: after a conversion was saved for it.
void refreshItemUnits(WidgetRef ref, {required String workspaceId, required String itemId, String? supplierId}) =>
    ref.invalidate(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: itemId, supplierId: supplierId)));

/// The offer of a line of [itemId], once the stock has answered: for code that starts a line (`startGoodsLine`) and cannot watch.
Future<LineUnitOffer> readLineUnitOffer(ProviderContainer container, {required String workspaceId, required String itemId, required LineUnitUse use, String? supplierId}) async {
  final item = await container.read(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: itemId, supplierId: supplierId)).future);
  return offerLineUnits(business: container.read(pickableUnitsProvider(workspaceId)), item: item, use: use);
}
