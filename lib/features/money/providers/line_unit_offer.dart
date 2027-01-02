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
import '../domain/standalone_invoice.dart'
    show
        lineUnitComposerHour,
        lineUnitDay,
        lineUnitFlatRate,
        lineUnitFlatRateUnEce,
        lineUnitHour,
        lineUnitMonth,
        lineUnitPiece,
        lineUnitSession,
        lineUnitSessionUnEce,
        lineUnitWeek,
        lineUnitYear;
import 'pickable_units_provider.dart';

/// What the line is for: it decides the unit a new line starts in.
enum LineUnitUse { sell, buy, receive }

/// What a line offers for its item.
/// [addable]: the business's units the item does not convert from yet (a conversion may be added for one of them).
typedef LineUnitOffer = ({List<LineUnit> units, String? startUnit, String? inventoryUnit, bool restricted, bool loading, List<LineUnit> addable});

/// The lump sum: what a delivery charge is one of.
const flatRateLineUnit = LineUnit(code: lineUnitFlatRate, unEceCode: lineUnitFlatRateUnEce);

/// The units the app adds to the business's own on a free line, with their UN/ECE codes.
const _appLineUnits = [
  LineUnit(code: lineUnitHour, unEceCode: 'HUR'),
  LineUnit(code: lineUnitDay, unEceCode: 'DAY'),
  LineUnit(code: lineUnitWeek, unEceCode: 'WEE'),
  LineUnit(code: lineUnitMonth, unEceCode: 'MON'),
  LineUnit(code: lineUnitYear, unEceCode: 'ANN'),
  flatRateLineUnit,
  LineUnit(code: lineUnitSession, unEceCode: lineUnitSessionUnEce),
];

/// The one list of units of a free line: the piece, the [business]'s own, those of the app it has none for, and the
/// unit [stored] with the line. A line stored in the hour of before is not offered the business's hour beside it.
List<LineUnit> freeLineUnits({required List<LineUnit> business, LineUnit? stored}) {
  final listed = [
    if (!business.any((u) => u.code == lineUnitPiece)) const LineUnit(code: lineUnitPiece, unEceCode: 'C62'),
    ...business,
    for (final own in _appLineUnits)
      if (!business.any((u) => u.code == own.code || u.unEceCode == own.unEceCode)) own,
  ];
  return [
    for (final u in listed)
      if (u.code != lineUnitHour || stored?.code != lineUnitComposerHour) u,
    if (stored != null && !listed.any((u) => u.code == stored.code)) stored,
  ];
}

/// The unit among [units] that stands for [code]: the one of that code, else, for a time or a flat rate of the app, the
/// business's own of the same UN/ECE code; null when none is offered.
LineUnit? offeredLineUnit(List<LineUnit> units, String code) {
  final same = units.where((u) => u.code == code).firstOrNull;
  if (same != null) return same;
  final un = _appLineUnits.where((u) => u.code == code).firstOrNull?.unEceCode;
  return un == null ? null : units.where((u) => u.unEceCode == un).firstOrNull;
}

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
        // the hour of before stands for the business's own on the line stored with it
        if ((u.code != lineUnitHour || !builtIn.any((b) => b.code == lineUnitComposerHour)) && seen.add(u.code)) u,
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

/// What the stock says of the units of an article, for a form that keeps something for one of them (a customer's code).
AsyncValue<ItemOrderUnits?> watchItemUnits(WidgetRef ref, {required String workspaceId, required String itemId}) =>
    ref.watch(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: itemId, supplierId: null)));

/// The units of the business, for the name of one of them.
List<LineUnit> watchBusinessUnits(WidgetRef ref, String workspaceId) => ref.watch(pickableUnitsProvider(workspaceId));

/// The units an item converts from are read again: after a conversion was saved for it.
void refreshItemUnits(WidgetRef ref, {required String workspaceId, required String itemId, String? supplierId}) =>
    ref.invalidate(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: itemId, supplierId: supplierId)));

/// The offer of a line of [itemId], once the stock has answered: for code that starts a line (`startGoodsLine`) and cannot watch.
Future<LineUnitOffer> readLineUnitOffer(ProviderContainer container, {required String workspaceId, required String itemId, required LineUnitUse use, String? supplierId}) async {
  final item = await container.read(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: itemId, supplierId: supplierId)).future);
  return offerLineUnits(business: container.read(pickableUnitsProvider(workspaceId)), item: item, use: use);
}
