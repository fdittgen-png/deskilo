// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4480 -- what the item's page and the items list read beside the registry: which items are at or below their
// reorder point, the group an item is in, its variants and its supplier articles. Each is read through the ports the editors
// use (StockReads, the item groups), so the page and its editors agree.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/guarded.dart';
import '../../money/providers/supplier_providers.dart' show shownWithSuppliers;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_reads.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_reorder.dart';
import '../domain/stock_sites.dart';
import '../domain/stock_variants.dart';
import 'recorded_stock.dart';
import 'stock_providers.dart';

/// The registry rows (by `StockRegistryRow.key`) at or below a reorder point, where the business keeps reorder
/// points; none otherwise, and none while the list is unread.
final stockLowKeysProvider = Provider.autoDispose.family<Set<String>, String>((
  ref,
  workspaceId,
) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  if (!features.contains(WorkspaceFeature.stockReorder)) return const {};
  final low =
      ref.watch(stockLowProvider(workspaceId)).value ??
      const <StockLowRow>[]; // empty-ok: an unread list marks nothing low
  return {
    for (final r in low)
      if (r.variantId == null) r.itemId else '${r.itemId}-${r.variantId}',
  };
});

/// #4483 -- the business's item groups, read once for every item whose group is shown (the desk grid names one per
/// row).
final stockItemGroupListProvider = FutureProvider.autoDispose.family<List<ItemGroup>, String>(
  (ref, workspaceId) => ref.watch(itemGroupsProvider).groups(workspaceId),
  name: 'stockItemGroupListProvider',
);

/// The name of the group the item is in; null when it is in none.
final stockItemGroupNameProvider = FutureProvider.autoDispose
    .family<String?, ({String workspaceId, String itemId})>((ref, key) async {
      final groups = ref.watch(itemGroupsProvider);
      final all = await ref.watch(stockItemGroupListProvider(key.workspaceId).future);
      final effective = await groups.effective(key.workspaceId, key.itemId);
      final id = effective.groupId;
      if (id == null) return null;
      return all.where((g) => g.id == id).firstOrNull?.name;
    }, name: 'stockItemGroupNameProvider');

/// The item's variants in use, as its variants editor saved them.
final stockItemVariantsProvider = FutureProvider.autoDispose
    .family<List<StockVariant>, ({String workspaceId, String itemId})>(
      (ref, key) =>
          StockReads(ref.watch(stockConfigCommandsProvider))
              .activeVariants(key.workspaceId, key.itemId),
      name: 'stockItemVariantsProvider',
    );

/// The stock settings of the item as they are stored and, where the business has groups, where each value comes from and the groups themselves: what
/// the item's page says of its uses. No config: the item has no stock side the reader may see.
final stockItemSettingsProvider = FutureProvider.autoDispose
    .family<({StockItemConfig? config, ItemEffective? inForce, List<ItemGroup> groups}), ({String workspaceId, String itemId})>(
      (ref, key) async {
        final reads = StockReads(
          ref.watch(stockConfigCommandsProvider),
          groups: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockItemGroups) ? ref.watch(itemGroupsProvider) : null,
        );
        final config = reads.item(key.workspaceId, key.itemId);
        final inForce = reads.settingsInForce(key.workspaceId, key.itemId);
        final groups = reads.itemGroups(key.workspaceId);
        return (config: await config, inForce: (await inForce).firstOrNull, groups: await groups);
      },
      retry: (_, _) => null,
      name: 'stockItemSettingsProvider',
    );

/// The supplier articles of the item, with the suppliers they name, invented while the app is filmed, and the unit its
/// group buys it in: what the item's page and the articles' editor both show. An article is saved with the id of its
/// supplier.
final stockItemMappingsProvider = FutureProvider.autoDispose
    .family<StockMappingsRead, ({String workspaceId, String itemId})>(
      (ref, key) => shownWithSuppliers(
        ref,
        key.workspaceId,
        StockReads(
          ref.watch(stockConfigCommandsProvider),
          groups: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockItemGroups)
              ? ref.watch(itemGroupsProvider)
              : null,
        ).mappingsOf(key.workspaceId, key.itemId),
        (read, keys) => (
          item: read.item,
          mappings: read.mappings,
          suppliers: recordingStockSuppliers(read.suppliers, keys),
          variants: read.variants,
          inheritedUnit: read.inheritedUnit,
        ),
      ),
      name: 'stockItemMappingsProvider',
      retry: (_, _) => null,
    );

/// What it takes to enter the opening stock: both rights, as the server asks.
const _mayEnterOpening = {WorkspacePermission.manageStock, WorkspacePermission.approveStockAdjustments};

/// The items whose opening stock the person may enter now, by id: those that never moved, and none for who does not hold
/// both rights. Every way to that page asks here. None either where the answer could not be had, as from a server that
/// does not know the question: no way is offered then, and a count brings the goods in as before.
final stockOpeningOfferProvider = FutureProvider.autoDispose.family<Set<String>, String>(
  (ref, workspaceId) async {
    if (!ref.watch(myPermissionsProvider).containsAll(_mayEnterOpening)) return const {};
    final operations = ref.watch(stockOperationsProvider);
    return guardRead(
      domain: 'stock',
      message: 'the items that never moved could not be read',
      read: () async => {for (final item in await operations.neverMoved(workspaceId)) item.itemId},
      fallback: (_) => const <String>{}, // empty-ok: no way to the page is offered then, the count is
    );
  },
  name: 'stockOpeningOfferProvider',
  retry: (_, _) => null,
);

/// Whether the business keeps goods in more than one place: only then does an item without a home place say so. False
/// while the places load or when they could not be read.
final stockSeveralPlacesProvider = Provider.autoDispose.family<bool, String>((ref, workspaceId) {
  final places = ref.watch(stockPlaceConfigsProvider(workspaceId)).value; // empty-ok: nothing is said about places nobody read
  return places != null && stockRealPlaces(places).length > 1;
});
