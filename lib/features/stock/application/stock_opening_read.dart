// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page "Enter what is on your shelves" reads before a person types: the items that never moved with what each
// line needs to know, the places goods can stand at, and the place the opening is booked from.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/guarded.dart';
import '../domain/item_group_params.dart';
import '../domain/stock_config.dart';
import '../domain/stock_opening.dart';
import '../domain/stock_operations.dart';
import '../domain/stock_page.dart';
import '../providers/stock_providers.dart';
import 'stock_reads.dart';

/// Everything the page needs of the stock.
class StockOpeningData {
  const StockOpeningData({required this.items, required this.places, required this.openingPlaceId});

  /// The lines, in the order of the items' names.
  final List<StockOpeningItem> items;

  /// The places goods can be put at, by code; the server's own are never among them.
  final List<StockPlaceConfig> places;

  /// The business's place of the kind `opening`; null while its stock was never opened.
  final String? openingPlaceId;
}

/// How many items are asked for at the same time.
const int _atOnce = 20;

/// Reads what never moved in a business, with what the lines need.
final stockOpeningProvider = FutureProvider.autoDispose.family<StockOpeningData, String>((ref, workspaceId) async {
  final config = ref.watch(stockConfigCommandsProvider);
  final groups = ref.watch(stockTagsProvider) ? ref.watch(itemGroupsProvider) : null;
  final reads = StockReads(config, groups: groups);
  // The three lists are read side by side. When two of them fail, the first await tells its failure and nobody comes to
  // await the other one: `ignore` keeps that from being an error without a listener.
  final named = ref.watch(stockQueriesProvider).items(workspaceId)..ignore();
  final untouched = ref.watch(stockOperationsProvider).neverMoved(workspaceId)..ignore();
  final all = await config.places(workspaceId);
  final never = await untouched;
  final names = {for (final i in await named) i.id: i};
  final ids = {for (final n in never) n.itemId}.toList();
  final kept = <String, ({StockItemConfig config, bool perPiece})>{};
  for (var at = 0; at < ids.length; at += _atOnce) {
    await Future.wait([
      for (final id in ids.skip(at).take(_atOnce))
        () async {
          final item = await config.item(workspaceId, id);
          if (item == null) return;
          // a tag mode that could not be read leaves the item untagged: the server then refuses the line and says why
          final perPiece = await guardRead(
            domain: 'stock',
            message: 'the tag mode of an item could not be read',
            read: () => reads.tagsEachPiece(workspaceId, id),
            fallback: (_) => false,
          );
          kept[id] = (config: item, perPiece: perPiece);
        }(),
    ]);
  }
  final homes = ids.isEmpty
      ? (items: const <String, String>{}, variants: const <String, String>{})
      : await config.homes(workspaceId, ids);
  return StockOpeningData(
    items: [
      for (final n in never)
        if (kept[n.itemId] case final k?) _itemOf(n, k.config, names[n.itemId], homes, perPiece: k.perPiece),
    ],
    places: [
      for (final p in all)
        if (p.active && p.isAddressable) p,
    ]..sort((a, b) => a.code.compareTo(b.code)),
    openingPlaceId: all.where((p) => p.placePart == StockPlacePart.opening).firstOrNull?.id,
  );
}, name: 'stockOpeningProvider', retry: (_, _) => null);

/// The line of [never], from its settings, its name and the homes that were read.
StockOpeningItem _itemOf(
  StockNeverMoved never,
  StockItemConfig config,
  StockItem? named,
  ({Map<String, String> items, Map<String, String> variants}) homes, {
  required bool perPiece,
}) => StockOpeningItem(
  itemId: never.itemId,
  name: named?.name ?? never.itemId,
  unit: config.inventoryUnit,
  tracking: ItemTracking.of(config.tracking),
  variantId: never.variantId,
  variantLabel: never.variantLabel,
  // the code of the line's own variant, else one that names no variant
  code:
      (config.codes.where((c) => c.variantId == never.variantId).firstOrNull ??
              config.codes.where((c) => c.variantId == null).firstOrNull)
          ?.code,
  homePlaceId: homes.variants[never.variantId] ?? homes.items[never.itemId],
  perPiece: perPiece,
);
