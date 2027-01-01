// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4361 (G12) -- Item groups (`/stock/groups`): the groups of the stock with their sub-groups, the settings each
// one carries and how many items belong to it. Whoever may manage the stock adds a group and opens one to change
// it (the server asks the same); a person who may only look reads them. A read that fails says so and offers
// Try again: it is never an empty list.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../money/domain/till_category.dart';
import '../../money/providers/till_drawer_providers.dart' show tillCategoriesProvider;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_page.dart' show StockItem;
import '../domain/stock_service_creator.dart';
import '../providers/stock_providers.dart';
import '../providers/workspace_units_providers.dart';
import 'item_group_sheet.dart';
import 'item_group_text.dart';
import 'stock_read_failed.dart';

class ItemGroupsScreen extends ConsumerWidget {
  const ItemGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mayManage = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final groups = workspaceId == null ? null : ref.watch(itemGroupListProvider(workspaceId));
    // #4795 slice 4 -- a Records page: the groups in a table at the desk, cards on a phone, "New group" in the bar
    return MasterListPage(
      title: l10n.itemGroupsTitle,
      create: mayManage
          ? ListNew(
              key: const ValueKey('item-group-add'),
              label: l10n.itemGroupsAdd,
              onPressed: workspaceId == null || groups?.value == null
                  ? null
                  : () => _GroupList.open(context, ref, workspaceId, groups!.requireValue, null),
            )
          : null,
      actions: [HelpDot(l10n.itemGroupsTitle, anchor: MoneyHelpAnchor.moneyStockGroups)],
      table: workspaceId == null || groups == null
          ? const LoadingView()
          : StockRead(
              keyName: 'item-groups',
              fills: true,
              value: groups,
              onRetry: () => ref.invalidate(itemGroupListProvider(workspaceId)),
              data: (list) => _GroupList(workspaceId: workspaceId, groups: list, mayManage: mayManage),
            ),
    );
  }
}

class _GroupList extends ConsumerWidget {
  const _GroupList({required this.workspaceId, required this.groups, required this.mayManage});

  final String workspaceId;
  final List<ItemGroup> groups;
  final bool mayManage;

  static Future<void> open(BuildContext context, WidgetRef ref, String workspaceId, List<ItemGroup> groups, ItemGroup? group) async {
    // the home zones are a choice, not a need: a failed read opens the sheet without them
    final places = await guardRead(
      domain: 'stock',
      message: 'the places could not be read for a group',
      read: () => ref.read(stockPlaceConfigsProvider(workspaceId).future),
      fallback: (_) => const <StockPlaceConfig>[],
    );
    // what an item costs or sells for: only for someone who may manage services AND see the finances
    final held = ref.read(myPermissionsProvider);
    final finance = held.contains(WorkspacePermission.manageServices) && held.contains(WorkspacePermission.viewFinances);
    final vat = finance ? await offeredVatChoices(ref.read(stockServiceCreatorProvider), workspaceId) : const <StockVatChoice>[];
    // the deposit item is a choice too
    final items = await guardRead(
      domain: 'stock',
      message: 'the items could not be read for a group',
      read: () => ref.read(stockItemsProvider(workspaceId).future),
      fallback: (_) => const <StockItem>[],
    );
    final units = await pickableUnitsOf(ref, workspaceId, keep: group?.params['inventory_unit'] as String?);
    // #4530 -- the till categories are a choice too: a failed read opens the sheet with the group's own only
    final tillCategories = await guardRead(
      domain: 'stock',
      message: 'the till categories could not be read for a group',
      read: () => ref.read(tillCategoriesProvider(workspaceId).future),
      fallback: (_) => const <TillCategory>[], // empty-ok: the sheet still offers the group's own category, as stored
    );
    if (!context.mounted) return;
    final saved = await showItemGroupSheet(context, ref.read(itemGroupsProvider), workspaceId: workspaceId, group: group, groups: groups, choices: (places: places, vat: vat, finance: finance, items: items, units: units,
        labels: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockLabels),
        stockOnKeys: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterStockOnKeys), tillCategories: tillCategories));
    if (saved) ref.invalidate(itemGroupListProvider(workspaceId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String facts(ItemGroup g) => [l10n.stockCyclePlanItemsCount(g.items), itemGroupSummary(l10n, format, g)].where((t) => t.isNotEmpty).join(' · ');
    Widget name(ItemGroup g) => Row(
      children: [
        if (g.parentId != null) const SizedBox(width: AppSpacing.lg),
        Icon(g.parentId == null ? Icons.folder_outlined : Icons.subdirectory_arrow_right, size: AppSpacing.lg),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: Text(g.name, key: ValueKey('item-group-${g.id}'), overflow: TextOverflow.ellipsis)),
      ],
    );
    return RecordsTable<ItemGroup>(
      tableId: 'stock-item-groups',
      rows: groups,
      keyOf: (g) => g.id,
      searchText: (g) => '${g.name} ${itemGroupSummary(l10n, format, g)}',
      onOpen: (g) {
        if (mayManage) unawaited(open(context, ref, workspaceId, groups, g));
      },
      empty: EmptyState(key: const ValueKey('item-groups-empty'), icon: Icons.folder_outlined, title: l10n.itemGroupsEmpty),
      columns: [
        RecordColumn(id: 'name', label: l10n.itemGroupName, flex: 2, cell: (context, g) => name(g), sortKey: (g) => g.name),
        RecordColumn(id: 'items', label: l10n.stockItemsTitle, kind: RecordColumnKind.number, rank: 0, cell: (context, g) => Text(l10n.stockCyclePlanItemsCount(g.items)), sortKey: (g) => g.items),
        RecordColumn(id: 'settings', label: l10n.stockColSettings, rank: 1, flex: 3, cell: (context, g) => Text(itemGroupSummary(l10n, format, g), overflow: TextOverflow.ellipsis)),
      ],
      cardBuilder: (context, g) => ListTile(
        key: ValueKey('item-group-${g.id}'),
        contentPadding: EdgeInsetsDirectional.only(start: g.parentId == null ? AppSpacing.md : AppSpacing.xl + AppSpacing.sm),
        leading: Icon(g.parentId == null ? Icons.folder_outlined : Icons.subdirectory_arrow_right),
        title: Text(g.name),
        subtitle: Text(facts(g)),
      ),
    );
  }
}
