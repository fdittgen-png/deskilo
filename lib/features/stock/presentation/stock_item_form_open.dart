// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways into the form for goods: a new item, and the change of one, from the stock pages and from the services.
// What the form starts from is read here, once, before it opens.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_item_save.dart';
import '../application/stock_reads.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/item_composition.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_reorder.dart';
import '../domain/stock_service_creator.dart';
import '../domain/stock_variants.dart';
import '../domain/workspace_units.dart';
import '../providers/item_composition_providers.dart';
import '../providers/stock_providers.dart';
import '../providers/workspace_units_providers.dart';
import 'stock_item_form.dart';
import 'stock_item_form_at.dart' show StockItemFormPlace;
import 'stock_item_group_draft.dart';

/// The lists of the form, read; each says for itself when it could not be.
Future<({StockFormRead<StockVatChoice> vat, StockFormRead<StockPlaceConfig> places})> _lists(
  BuildContext context,
  StockServiceCreator services,
  String workspaceId, {
  String? keepRate,
}) async {
  // the form may be read again after the page under it was rebuilt: the container stays, the page's ref does not
  final container = ProviderScope.containerOf(context, listen: false);
  final vat = StockFormRead<StockVatChoice>(() => services.vatChoices(workspaceId, keep: keepRate));
  final places = StockFormRead<StockPlaceConfig>(() => container.refresh(stockPlaceConfigsProvider(workspaceId).future));
  await Future.wait([vat.read(), places.read()]);
  return (vat: vat, places: places);
}

/// The saves of one form, over the ports of the business.
StockItemSave _saves(WidgetRef ref, StockServiceCreator services, String workspaceId, {String? itemId, StockItemFormStart? start, StockItemUsesSetup? uses}) => StockItemSave(
  services: services,
  commands: ref.read(stockConfigCommandsProvider),
  groups: itemGroupsIfOn(ref),
  registry: ref.read(stockRegistryProvider),
  workspaceId: workspaceId,
  itemId: itemId,
  // asked for the components only where items are made of others
  compositions: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockRecipes) ? ref.read(itemCompositionsProvider) : null,
  compositionRevision: uses?.compositions?.value?.where((c) => c.variantId == null).firstOrNull?.revision ?? 0,
  stored: start?.values,
  config: start?.config,
  reorder: uses?.reorder == null
      ? null
      : StockItemReorderSave(ref.read(stockReorderProvider), points: reorderPointsOf(uses!.reorder!.value ?? const [], itemId ?? '')), // empty-ok: the form says itself that they were not read
);

/// What the uses of an item need; for the stored item [itemId] with its variants and components, read or said to be unread.
Future<StockItemUsesSetup> _usesOf(BuildContext context, String workspaceId, {String? itemId}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final commands = container.read(stockConfigCommandsProvider);
  final features = container.read(enabledFeaturesSyncProvider);
  final recipes = features.contains(WorkspaceFeature.stockRecipes);
  final compositions = container.read(itemCompositionsProvider);
  final variants = itemId == null ? null : StockFormRead<StockVariant>(() => StockReads(commands).variants(workspaceId, itemId));
  final made = itemId == null || !recipes ? null : StockFormRead<ItemComposition>(() => compositions.compositions(workspaceId, itemId));
  final groups = features.contains(WorkspaceFeature.stockItemGroups) ? container.read(itemGroupsProvider) : null;
  final held = container.read(myPermissionsProvider);
  // the two rights the server asks for before a price moves
  final mayPrices = held.contains(WorkspacePermission.manageServices) && held.contains(WorkspacePermission.viewFinances);
  // a business without groups needs the settings too: they say what unit and VAT the item is bought with
  final settings = itemId == null || (groups == null && !mayPrices)
      ? null
      : StockFormRead(() => StockReads(commands, groups: container.read(itemGroupsProvider)).settingsInForce(workspaceId, itemId));
  final costs = itemId == null || !mayPrices ? null : StockFormRead(() => StockReads(commands).articlesOf(workspaceId, itemId));
  final group = groups == null
      ? null
      : StockItemGroupSetup(
          groups: StockFormRead(() => StockReads(commands, groups: groups).itemGroups(workspaceId)),
          effective: settings,
          mayPrices: mayPrices,
          move: itemId == null ? null : (to) => StockReads(commands, groups: groups).groupMove(workspaceId, itemId, to),
        );
  // the server takes a reorder point only from whoever may change the stock
  final reorder = !features.contains(WorkspaceFeature.stockReorder) || !held.contains(WorkspacePermission.manageStock)
      ? null
      : StockFormRead(() => itemId == null ? Future.value(const <StockReorderPoint>[]) : container.read(stockReorderProvider).points(workspaceId));
  await Future.wait([?variants?.read(), ?made?.read(), if (group != null) group.read() else ?settings?.read(), ?costs?.read(), ?reorder?.read()]);
  return StockItemUsesSetup(
    container: container,
    commands: commands,
    workspaceId: workspaceId,
    lots: features.contains(WorkspaceFeature.stockLots),
    components: recipes,
    dimensions: StockFormRead(() => StockReads(commands).dimensions(workspaceId)),
    items: StockFormRead(() => container.read(stockItemsProvider(workspaceId).future)),
    variants: variants,
    compositions: made,
    group: group,
    reorder: reorder,
    settings: settings,
    costs: costs,
  );
}

/// The way from a form to the item that has a barcode already: its own form over this one, which keeps what was typed.
Future<void> Function(String itemId) _holderOf(BuildContext context, WidgetRef ref, String workspaceId) => (itemId) async {
  if (context.mounted) await StockItemForms.openItem(context, ref, workspaceId: workspaceId, itemId: itemId);
};

/// Whether the business sells at the till.
bool _tillOn(WidgetRef ref) => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterReceipts);

/// Says that the form could not be opened, and answers that nothing was saved.
bool _notRead(BuildContext context) {
  if (context.mounted) AppSnack.error(context, context.l10n.stockReadFailed);
  return false;
}

/// Opens the form for goods.
abstract final class StockItemForms {
  /// Opens it for a new item; the id of the one that was made, null when the form was left.
  static Future<String?> openNew(BuildContext context, WidgetRef ref, String workspaceId) async {
    final services = ref.read(stockServiceCreatorProvider);
    if (services == null) return null;
    return guardRead(
      domain: 'stock',
      message: 'the form of a new item could not read what it needs',
      read: () async {
        final lists = await _lists(context, services, workspaceId);
        final chargesVat = await services.chargesVat(workspaceId);
        final units = await pickableUnitsOf(ref, workspaceId);
        final lastRate = await guardRead<String?>(
          domain: 'stock',
          message: 'the rate of the last item was not read',
          read: () => services.lastItemRate(workspaceId),
          fallback: (_) => null,
        );
        if (!context.mounted) return null;
        final uses = await _usesOf(context, workspaceId);
        if (!context.mounted) return null;
        final saves = _saves(ref, services, workspaceId, uses: uses);
        final made = await StockItemForm.show(
          context,
          saves,
          StockItemFormSetup(
            vat: lists.vat,
            places: lists.places,
            units: units,
            separator: ref.read(stockAddressSeparatorProvider),
            currency: ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
            unit: ref.read(stockWeighedGoodsProvider) ? 'kg' : 'piece',
            chargesVat: chargesVat,
            lastRate: lastRate,
            uses: uses,
            example: uses.example,
            tillOn: _tillOn(ref),
          ),
          onOpenItem: _holderOf(context, ref, workspaceId),
        );
        if (made && context.mounted) await savedTo(ref, const ['services']);
        return made ? saves.itemId : null;
      },
      fallback: (_) {
        _notRead(context);
        return null;
      },
    );
  }

  /// Opens it for the item [itemId]; true when something of it was saved. A person who may change only a part
  /// sees all of it and is told who may change the rest. [onServiceSettings] opens what else its service holds,
  /// [at] is the place the form opens at.
  static Future<bool> openItem(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String itemId,
    Future<void> Function()? onServiceSettings,
    StockItemFormPlace? at,
  }) async {
    final services = ref.read(stockServiceCreatorProvider);
    if (services == null) return false;
    final held = ref.read(myPermissionsProvider);
    final mayStock = held.contains(WorkspacePermission.manageStock);
    return guardRead(
      domain: 'stock',
      message: 'the form of an item could not read what it needs',
      read: () async {
        final commands = ref.read(stockConfigCommandsProvider);
        final groups = itemGroupsIfOn(ref);
        final facts = await services.facts(itemId);
        final stock = await _stockSide(commands, workspaceId, itemId, needed: mayStock);
        if (!context.mounted) return false;
        if (facts == null || (mayStock && stock == null)) return _notRead(context);
        final group = await _groupUnits(StockReads(commands, groups: groups), workspaceId, itemId);
        if (!context.mounted) return false;
        final lists = await _lists(context, services, workspaceId, keepRate: facts.vatRateId);
        final chargesVat = await services.chargesVat(workspaceId);
        final config = stock?.config;
        final units = await _unitsWith(ref, workspaceId, {config?.inventoryUnit, config?.ownSale?.unit, group.saleUnit, config?.ownPurchase?.unit, group.purchaseUnit});
        if (!context.mounted) return false;
        final uses = mayStock ? await _usesOf(context, workspaceId, itemId: itemId) : null;
        if (!context.mounted) return false;
        final whole = uses?.compositions?.value?.where((c) => c.variantId == null).firstOrNull;
        final start = _startOf(facts, stock, uses, whole);
        final saved = await StockItemForm.show(
          context,
          _saves(ref, services, workspaceId, itemId: itemId, start: start, uses: uses),
          StockItemFormSetup(
            vat: lists.vat,
            places: lists.places,
            units: units,
            separator: ref.read(stockAddressSeparatorProvider),
            currency: ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
            unit: start.values.unit,
            chargesVat: chargesVat,
            groupSaleUnit: group.saleUnit,
            groupPurchaseUnit: group.purchaseUnit,
            mayServices: held.contains(WorkspacePermission.manageServices),
            mayStock: mayStock,
            uses: uses,
            example: uses?.example,
            tillOn: _tillOn(ref),
            at: at,
          ),
          start: start,
          onServiceSettings: onServiceSettings,
          onOpenItem: _holderOf(context, ref, workspaceId),
        );
        if (saved && context.mounted) await savedTo(ref, const ['services']);
        return saved;
      },
      fallback: (_) => _notRead(context),
    );
  }
}

/// The units the item's group gives it; none where they could not be read.
Future<GroupUnitDefaults> _groupUnits(StockReads reads, String workspaceId, String itemId) => guardRead<GroupUnitDefaults>(
  domain: 'stock',
  message: 'the group units of an item were not read for its form',
  read: () => reads.groupUnits(workspaceId, itemId),
  fallback: (_) => GroupUnitDefaults.none, // empty-ok: the units of selling and buying then read as the unit itself
);

/// The units the form offers, those of [kept] among them although they are no longer offered elsewhere.
Future<List<WorkspaceUnit>> _unitsWith(WidgetRef ref, String workspaceId, Set<String?> kept) async {
  final units = <String, WorkspaceUnit>{};
  for (final keep in kept) {
    for (final u in await pickableUnitsOf(ref, workspaceId, keep: keep)) {
      units.putIfAbsent(u.code, () => u);
    }
  }
  return units.values.toList();
}

/// The stored item as its form starts from it: its service in [facts], its [stock] side, and what [uses] and [whole] read of
/// its variants and components.
StockItemFormStart _startOf(StockServiceFacts facts, ({StockItemConfig config, String? home})? stock, StockItemUsesSetup? uses, ItemComposition? whole) {
  final config = stock?.config;
  final barcode = config == null ? null : itemBarcode(config);
  return (
    values: StockItemValues(
      name: facts.name,
      priceCents: facts.priceCents,
      vatRateId: facts.vatRateId,
      description: facts.description,
      unit: config?.inventoryUnit ?? '',
      barcode: barcode?.code ?? '',
      home: stock?.home,
      saleUnit: config?.ownSale?.unit ?? '',
      purchaseUnit: config?.ownPurchase?.unit ?? '',
      sellable: config?.sellable ?? true,
      purchasable: config?.purchasable ?? true,
      more: uses == null || config == null
          ? null
          : StockItemMore.of(config, groupId: uses.group?.effective?.value?.firstOrNull?.groupId, barcode: barcode, variants: uses.variants?.value ?? const [], components: componentDrafts(whole), reorder: reorderValuesOf(reorderPointsOf(uses.reorder?.value ?? const [], config.itemId))), // empty-ok: the form says itself that they were not read
    ),
    config: config,
  );
}

/// The stock settings and the home place of an item. Where the person may not change them ([needed] is false) a read
/// that fails leaves them out of the form instead of closing it.
Future<({StockItemConfig config, String? home})?> _stockSide(
  StockConfigCommands commands,
  String workspaceId,
  String itemId, {
  required bool needed,
}) async {
  if (needed) return readItemStock(commands, workspaceId, itemId);
  return guardRead(
    domain: 'stock',
    message: 'the stock settings of an item were not read for its form',
    read: () => readItemStock(commands, workspaceId, itemId),
    fallback: (_) => null,
  );
}
