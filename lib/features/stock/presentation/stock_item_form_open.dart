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
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_item_save.dart';
import '../application/stock_reads.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_service_creator.dart';
import '../domain/workspace_units.dart';
import '../providers/stock_providers.dart';
import '../providers/workspace_units_providers.dart';
import 'stock_item_form.dart';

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
StockItemSave _saves(WidgetRef ref, StockServiceCreator services, String workspaceId, {String? itemId, StockItemFormStart? start}) => StockItemSave(
  services: services,
  commands: ref.read(stockConfigCommandsProvider),
  registry: ref.read(stockRegistryProvider),
  workspaceId: workspaceId,
  itemId: itemId,
  stored: start?.values,
  config: start?.config,
);

/// The way from a form to the item that has a barcode already: its own form over this one, which keeps what was typed.
Future<void> Function(String itemId) _holderOf(BuildContext context, WidgetRef ref, String workspaceId) => (itemId) async {
  if (context.mounted) await StockItemForms.openItem(context, ref, workspaceId: workspaceId, itemId: itemId);
};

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
        final saves = _saves(ref, services, workspaceId);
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
  /// sees all of it and is told who may change the rest. [onServiceSettings] opens what else its service holds.
  static Future<bool> openItem(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required String itemId,
    Future<void> Function()? onServiceSettings,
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
        final group = await guardRead<GroupUnitDefaults>(
          domain: 'stock',
          message: 'the group units of an item were not read for its form',
          read: () => StockReads(commands, groups: groups).groupUnits(workspaceId, itemId),
          fallback: (_) => GroupUnitDefaults.none, // empty-ok: the sale unit then reads as the unit itself
        );
        if (!context.mounted) return false;
        final lists = await _lists(context, services, workspaceId, keepRate: facts.vatRateId);
        final chargesVat = await services.chargesVat(workspaceId);
        final config = stock?.config;
        final units = <String, WorkspaceUnit>{};
        for (final keep in {config?.inventoryUnit, config?.ownSale?.unit, group.saleUnit}) {
          for (final u in await pickableUnitsOf(ref, workspaceId, keep: keep)) {
            units.putIfAbsent(u.code, () => u);
          }
        }
        if (!context.mounted) return false;
        final StockItemFormStart start = (
          values: StockItemValues(
            name: facts.name,
            priceCents: facts.priceCents,
            vatRateId: facts.vatRateId,
            description: facts.description,
            unit: config?.inventoryUnit ?? '',
            barcode: config == null ? '' : itemBarcode(config)?.code ?? '',
            home: stock?.home,
            saleUnit: config?.ownSale?.unit ?? '',
            sellable: config?.sellable ?? true,
            purchasable: config?.purchasable ?? true,
          ),
          config: config,
        );
        final saved = await StockItemForm.show(
          context,
          _saves(ref, services, workspaceId, itemId: itemId, start: start),
          StockItemFormSetup(
            vat: lists.vat,
            places: lists.places,
            units: units.values.toList(),
            separator: ref.read(stockAddressSeparatorProvider),
            currency: ref.read(currentWorkspaceProvider).value?.currencyCode ?? '',
            unit: start.values.unit,
            chargesVat: chargesVat,
            groupSaleUnit: group.saleUnit,
            mayServices: held.contains(WorkspacePermission.manageServices),
            mayStock: mayStock,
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
