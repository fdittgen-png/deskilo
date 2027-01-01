// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business does with an item, on the item's page: a card for each use with its stored values and where each comes
// from, or in one word that the item is not used in this way. "Change" opens the form for goods at that use.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_registry.dart';
import '../providers/stock_item_providers.dart';
import '../providers/stock_providers.dart';
import 'item_group_text.dart';
import 'stock_item_form_at.dart';
import 'stock_item_sections.dart';
import 'stock_item_uses_draft.dart' show StockItemUse;
import 'stock_item_uses_section.dart' show stockItemUseName;
import 'stock_place_text.dart';
import 'stock_read_failed.dart';

/// What is in force for an item, and the groups of the business that say where it comes from.
typedef _InGroup = ({ItemEffective? inForce, List<ItemGroup> groups});

/// "Change" of one use on the item's page; it opens the form at [place].
class StockItemChangeButton extends StatelessWidget {
  const StockItemChangeButton({super.key, required this.place, required this.of, required this.onChange});

  final StockItemFormPlace place;

  /// The use in words: several buttons of the page say "Change", a screen reader hears which one this is.
  final String of;
  final void Function(StockItemFormPlace place) onChange;

  @override
  Widget build(BuildContext context) => Semantics(
    hint: of,
    child: KitActionButton(key: ValueKey('stock-item-change-${place.name}'), label: context.l10n.stockItemUseChange, tonal: true, showProgress: false, onPressed: () async => onChange(place)),
  );
}

/// The uses the stock settings hold: sold, bought, kept, followed by batch or date, packed. Sizes and components have cards
/// of their own.
class StockItemUseSections extends ConsumerWidget {
  const StockItemUseSections({
    super.key,
    required this.workspaceId,
    required this.itemId,
    required this.rows,
    required this.price,
    required this.home,
    required this.onSell,
    required this.onStock,
  });

  final String workspaceId;
  final String itemId;

  /// The item's rows of the registry, whose words name a size.
  final List<StockRegistryRow> rows;

  /// The price of one, with its label.
  final ({String label, String value}) price;

  /// The home place in words; null for an item without one.
  final String? home;

  /// Opens the form for selling; null for whoever may change neither the price nor the stock.
  final void Function(StockItemFormPlace place)? onSell;

  /// Opens the form for every other use; null for whoever may not change the stock.
  final void Function(StockItemFormPlace place)? onStock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, itemId: itemId);
    final read = ref.watch(stockItemSettingsProvider(key)).settledRead;
    if (read.value case final held?) {
      return held.config == null ? const SizedBox.shrink() : _sections(context, ref, held.config!, (inForce: held.inForce, groups: held.groups));
    }
    return read.error == null
        ? const LinearProgressIndicator()
        : StockReadFailed(keyName: 'stock-item-uses', error: read.error!, onRetry: () => ref.invalidate(stockItemSettingsProvider(key)));
  }

  /// The cards of the uses, from the stored [config] and what is in force for the item in its group, as [read].
  Widget _sections(BuildContext context, WidgetRef ref, StockItemConfig config, _InGroup read) {
    final inForce = read.inForce;
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final lots = features.contains(WorkspaceFeature.stockLots);
    String unit(String code) => stockUnitWord(l10n, code);
    String inForceUnit(String parameter) => unit('${inForce?.params[parameter]?.value ?? config.inventoryUnit}');
    // an own unit is sold and bought in without a group too
    final sale = config.ownSale?.unit, purchase = config.ownPurchase?.unit;
    final packs = config.units;
    final codes = [for (final c in config.codes) if (c.variantId == null) c];
    final tracking = ItemTracking.of(inForce?.params[ItemGroupParam.tracking.wire]?.value ?? config.tracking);
    final days = inForce?.params[ItemGroupParam.shelfLifeDays.wire]?.value ?? config.shelfLifeDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _use(context, StockItemFormPlace.sell, l10n.stockEditSellable, on: config.sellable, facts: [
          StockItemFact(label: price.label, value: price.value),
          _fact(context, read, groupParamSaleUnit, l10n.stockEditSaleUnit, sale == null ? inForceUnit(groupParamSaleUnit) : unit(sale)),
        ], more: [?_groupPrice(context, ref, read)]),
        _use(context, StockItemFormPlace.buy, l10n.stockEditPurchasable, on: config.purchasable, facts: [
          _fact(context, read, groupParamPurchaseUnit, l10n.stockEditPurchaseUnit, purchase == null ? inForceUnit(groupParamPurchaseUnit) : unit(purchase)),
        ]),
        _use(context, StockItemFormPlace.keep, stockItemUseName(l10n, StockItemUse.keep), on: config.stockable, facts: [
          _fact(context, read, ItemGroupParam.inventoryUnit.wire, l10n.stockEditInventoryUnit, unit(config.inventoryUnit)),
          // the group only proposes it to a new item: a stored one never follows it
          StockItemFact(label: l10n.stockRegistryHomePlace, value: home ?? l10n.stockRegistryHomeNone),
        ], more: [if (features.contains(WorkspaceFeature.stockReorder)) _ReorderPoints(workspaceId: workspaceId, itemId: itemId, rows: rows, unit: config.inventoryUnit)]),
        if (lots)
          _use(context, StockItemFormPlace.lots, stockItemUseName(l10n, StockItemUse.lots), on: tracking != ItemTracking.none, facts: [
            _fact(context, read, ItemGroupParam.tracking.wire, l10n.stockEditTracking, tracking == ItemTracking.lot ? l10n.stockEditTrackingLot : l10n.stockEditTrackingExpiry),
            if (days != null) _fact(context, read, ItemGroupParam.shelfLifeDays.wire, l10n.stockEditShelfLife, '$days'),
          ]),
        _use(context, StockItemFormPlace.packs, stockItemUseName(l10n, StockItemUse.packs), on: packs.isNotEmpty || codes.isNotEmpty, more: [
          for (final u in packs)
            StockItemLine(
              key: ValueKey('stock-item-pack-${u.unit}'),
              title: l10n.stockItemUsePackHolds(unit(u.unit), u.factorDen == 1 ? '${u.factorNum}' : '${u.factorNum}/${u.factorDen}', unit(config.inventoryUnit)),
              subtitle: [
                if (u.priceCents case final cents?) l10n.labelWithValue(l10n.servicesPrice, format.money(cents)),
                for (final c in codes) if (c.unit == u.unit) c.code,
              ].join(' · '),
            ),
          // a code without a pack is the item's own
          for (final c in codes)
            if (!packs.any((u) => u.unit == c.unit)) StockItemLine(title: l10n.labelWithValue(l10n.stockEditCode, c.code)),
        ]),
      ],
    );
  }

  /// The card of one use: its [facts] and [more] while it is [on], else one word.
  Widget _use(
    BuildContext context,
    StockItemFormPlace place,
    String title, {
    required bool on,
    List<Widget> facts = const [],
    List<Widget> more = const [],
  }) => StockItemSection(
    key: ValueKey('stock-item-section-use-${place.name}'),
    title: title,
    helpAnchor: MoneyHelpAnchor.moneyStockItemForm,
    lines: [
      if (!on) Text(context.l10n.itemGroupNo) else ...[if (facts.isNotEmpty) StockItemFacts(facts: facts), ...more],
    ],
    actions: [
      if (place == StockItemFormPlace.sell ? onSell : onStock case final change?) StockItemChangeButton(place: place, of: title, onChange: change),
    ],
  );

  /// A value with where it comes from, as the form says it; nothing where the item's group says nothing of it.
  Widget _fact(BuildContext context, _InGroup read, String parameter, String label, String value) {
    final l10n = context.l10n;
    final stored = read.inForce?.params[parameter];
    final source = itemValueSource(itemGroupProposal(read.groups, read.inForce?.groupId, parameter), stored?.value, own: stored?.own ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        StockItemFact(label: label, value: value),
        if (source != null)
          Text(source.group == null ? l10n.itemGroupOwn : l10n.itemGroupFrom(source.group!), key: ValueKey('stock-item-from-$parameter'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  /// What the group says of the price, in the words of the form: it is set in the group only. The margin and the rounding
  /// are for whoever may see what goods earn; null where there is nothing to say.
  Widget? _groupPrice(BuildContext context, WidgetRef ref, _InGroup read) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final mayPrices = held.contains(WorkspacePermission.manageServices) && held.contains(WorkspacePermission.viewFinances);
    final said = [
      for (final p in [groupParamSalePrice, if (mayPrices) ...[ItemGroupParam.targetMargin.wire, ItemGroupParam.priceRounding.wire]])
        if (!(read.inForce?.params[p]?.own ?? false))
          if (itemGroupProposal(read.groups, read.inForce?.groupId, p) case final from?) l10n.labelWithValue(itemGroupParamLabel(l10n, p), itemGroupValueText(l10n, appFormatOf(context), p, from.value)),
    ];
    return said.isEmpty ? null : Text(l10n.stockItemGroupOnly(said.join(' · ')), key: const ValueKey('stock-item-price-group'), style: Theme.of(context).textTheme.bodySmall);
  }
}

/// The points at which the item is ordered again, each with its size where it is one size's.
class _ReorderPoints extends ConsumerWidget {
  const _ReorderPoints({required this.workspaceId, required this.itemId, required this.rows, required this.unit});

  final String workspaceId;
  final String itemId;
  final List<StockRegistryRow> rows;
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(stockReorderPointsProvider(workspaceId)).settledRead;
    if (read.value case final all?) {
      final mine = [for (final p in all) if (p.itemId == itemId && p.active) p];
      if (mine.isEmpty) return Text(l10n.stockItemUseNoReorder);
      String said(String? variantId, ExactQuantity at) => [
        ?rows.where((r) => variantId != null && r.variantId == variantId).firstOrNull?.variantLabel,
        stockQuantityShown(context, at, unit),
      ].join(' ');
      return StockItemFact(label: l10n.stockReorderPointTitle, value: [for (final p in mine) said(p.variantId, p.reorderPoint)].join(' · '));
    }
    return read.error == null
        ? const LinearProgressIndicator()
        : StockReadFailed(keyName: 'stock-item-reorder', error: read.error!, onRetry: () => ref.invalidate(stockReorderPointsProvider(workspaceId)));
  }
}
