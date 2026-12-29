// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4480 -- what an item's page shows, a section at a time, each with its own worded actions that open the editors
// the business already has (no second editor): the item in the form for goods; the home place, the
// stock settings, the group, the tags, the variants and the supplier articles in theirs. The rights decide the
// actions as the server does: `manageServices` or `manageStock` for the item's form, `manageStock` for the rest; a reader sees
// the sections and no action. A save reads the item again, so the page shows what was saved.
// #4483 -- the actions are the item's declared ones (stock_item_actions.dart), as on the list's chips and toolbar.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/service_item.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_item_attention.dart';
import '../domain/stock_registry.dart';
import '../providers/item_composition_providers.dart';
import '../providers/item_customer_codes_provider.dart';
import '../providers/stock_item_providers.dart';
import '../providers/stock_providers.dart';
import 'item_composition_section.dart';
import 'stock_item_actions.dart';
import 'stock_item_card.dart' show stockItemHome;
import 'stock_item_form_at.dart';
import 'stock_item_parts.dart';
import 'stock_item_price.dart';
import 'stock_item_sections.dart';
import 'stock_item_use_sections.dart';
import 'stock_place_text.dart';

/// The words of what an item needs.
String stockAttentionText(AppLocalizations l10n, StockAttention a) =>
    switch (a) {
      StockAttention.belowReorder => l10n.stockItemAttentionLow,
      StockAttention.noPrice => l10n.stockItemAttentionNoPrice,
    };

/// The sections of the item [itemId], from its registry [rows] (the item, or one row per variant) and its
/// [service] (null when it cannot be read: no Edit of name, price and VAT then).
class StockItemView extends ConsumerWidget {
  const StockItemView({
    super.key,
    required this.workspaceId,
    required this.itemId,
    required this.rows,
    required this.service,
    required this.services,
  });

  final String workspaceId;
  final String itemId;
  final List<StockRegistryRow> rows;
  final ServiceItem? service;

  /// The business's services, whose categories the service editor proposes.
  final List<ServiceItem> services;

  StockRegistryRow get _main =>
      rows.where((r) => r.variantId == null).firstOrNull ?? rows.first;

  /// The item's actions, as the list's chips and toolbar open them (#4483).
  StockItemActions _actions(BuildContext context, WidgetRef ref) =>
      StockItemActions(context, ref, workspaceId: workspaceId, services: services);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final held = ref.watch(myPermissionsProvider);
    final mayManage = held.contains(WorkspacePermission.manageStock);
    final features = ref.watch(enabledFeaturesSyncProvider);
    final groupsOn = features.contains(WorkspaceFeature.stockItemGroups);
    final tagsOn = ref.watch(stockTagsProvider);
    final low = ref.watch(stockLowKeysProvider(workspaceId));
    final attention = {
      for (final r in rows) ...stockAttentionOf(r, low),
    }.toList()..sort((a, b) => a.index.compareTo(b.index));
    void change(StockItemFormPlace at) => unawaited(_actions(context, ref).editAt(itemId, at));
    // A handful of sections: all of them built, so each is found and read where it stands.
    return SingleChildScrollView(
      key: ValueKey('stock-item-sections-$itemId'),
      padding: AppSpacing.gutterAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (attention.isNotEmpty) ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final a in attention)
                  StatusChip(
                    key: ValueKey('stock-item-attention-${a.name}'),
                    label: stockAttentionText(l10n, a),
                    tone: StatusTone.warn,
                  ),
              ],
            ),
            const FormGap(),
          ],
          _overview(
            context,
            ref,
            held.contains(WorkspacePermission.manageServices) || held.contains(WorkspacePermission.manageStock),
          ),
          StockItemUseSections(
            workspaceId: workspaceId,
            itemId: itemId,
            rows: rows,
            price: _price(context, StockItemPrices.watch(ref)),
            home: stockItemHome(context, _main, ref.watch(stockAddressSeparatorProvider), several: false),
            onSell: mayManage || held.contains(WorkspacePermission.manageServices) ? change : null,
            onStock: mayManage ? change : null,
          ),
          _stock(context, ref, mayManage),
          if (mayManage && (groupsOn || tagsOn))
            StockItemGroupSection(
              workspaceId: workspaceId,
              row: _main,
              services: services,
              groupsOn: groupsOn,
              tagsOn: tagsOn,
            ),
          StockItemVariantsSection(
            workspaceId: workspaceId,
            row: _main,
            services: services,
            mayManage: mayManage,
          ),
          if (features.contains(WorkspaceFeature.stockRecipes))
            ItemCompositionSection(
              workspaceId: workspaceId,
              row: _main,
              mayWrite: held.contains(WorkspacePermission.manageServices) || mayManage,
              onChange: mayManage ? change : null,
            ),
          if (mayManage)
            StockItemSuppliersSection(
              workspaceId: workspaceId,
              row: _main,
              services: services,
            ),
          if (ref.watch(itemCustomerCodesProvider) case final codes?)
            StockItemSection(
              key: const ValueKey('stock-item-section-customer-codes'),
              title: l10n.customerCodesOfItemTitle,
              helpAnchor: MoneyHelpAnchor.moneyCustomerCodes,
              lines: [codes(workspaceId: workspaceId, itemId: itemId)],
            ),
        ],
      ),
    );
  }

  /// The price of one as the overview and the use "sold" say it, with its label.
  ({String label, String value}) _price(BuildContext context, StockItemPrices prices) => (
    label: prices.label(context.l10n),
    value: prices.price(context, _main, cents: service?.priceCents ?? _main.priceCents),
  );

  Widget _overview(BuildContext context, WidgetRef ref, bool mayEditService) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final main = _main;
    final prices = StockItemPrices.watch(ref);
    final price = _price(context, prices);
    final vat = prices.vat(context, main);
    final cost = !main.costVisible
        ? l10n.stockRegistryCostHidden
        : main.costMinor == null
        ? l10n.stockRegistryCostUnknown
        : format.money(main.costMinor!);
    final editable = service;
    return StockItemSection(
      key: const ValueKey('stock-item-section-overview'),
      title: l10n.stockItemSectionOverview,
      lines: [
        StockItemFacts(
          facts: [
            StockItemFact(
              label: price.label,
              value: price.value,
            ),
            if (vat != null)
              StockItemFact(label: l10n.stockItemFactVat, value: vat),
            if (main.unit.isNotEmpty)
              StockItemFact(label: l10n.standaloneInvoiceLineUnit, value: stockUnitWord(l10n, main.unit)),
            if (main.barcode case final code?)
              StockItemFact(label: l10n.stockItemFactBarcode, value: code),
            StockItemFact(label: l10n.stockItemFactCost, value: cost),
          ],
        ),
      ],
      actions: [
        if (mayEditService && editable != null)
          KitActionButton(
            key: stockItemActionKey(StockItemActionKind.details, main),
            label: l10n.stockItemEditDetails,
            tonal: true,
            showProgress: false,
            onPressed: () => _actions(context, ref).editDetails(editable),
          ),
      ],
    );
  }

  Widget _stock(BuildContext context, WidgetRef ref, bool mayManage) {
    final l10n = context.l10n;
    final separator = ref.watch(stockAddressSeparatorProvider);
    // The places only feed the home place's choice: read while the section shows.
    ref.watch(stockPlaceConfigsProvider(workspaceId));
    final acts = _actions(context, ref);
    final several = ref.watch(stockSeveralPlacesProvider(workspaceId));
    final composed = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockRecipes) &&
        (ref.watch(itemCompositionListProvider((workspaceId: workspaceId, itemId: itemId))).settled?.any((c) => c.parts.isNotEmpty) ?? false);
    final opens = ref.watch(stockOpeningOfferProvider(workspaceId)).value?.contains(itemId) ?? false;
    // null: a business with one place says nothing about an item without a home place
    String? home(StockRegistryRow r) {
      final said = stockItemHome(context, r, separator, several: several);
      return said == null || r.homeAddressPath == null ? said : l10n.stockRegistryHome(said);
    }
    String onHand(StockRegistryRow r) => l10n.stockRegistryOnHand(
      stockQuantityShown(context, r.onHand, r.unit),
    );
    return StockItemSection(
      key: const ValueKey('stock-item-section-stock'),
      title: l10n.stockItemSectionStock,
      lines: [
        for (final r in rows)
          StockItemLine(
            key: ValueKey('stock-item-stock-${r.key}'),
            title: r.variantLabel ?? onHand(r),
            subtitle: r.variantLabel == null
                ? home(r)
                : [onHand(r), ?home(r)].join(' · '),
            // the form holds the home place of the item; one size has its own here
            action: !mayManage || r.variantId == null
                ? null
                : TextButton.icon(
                    key: stockItemActionKey(StockItemActionKind.home, r),
                    icon: const Icon(Icons.place_outlined),
                    label: Text(l10n.stockItemEditHome),
                    onPressed: () => unawaited(acts.editHome(r)),
                  ),
          ),
        const FormGap.small(),
        StockItemPlaces(workspaceId: workspaceId, itemId: itemId),
      ],
      actions: [
        // the page reads the components for their own card: what is packed from them is received nowhere
        if (opens && !composed)
          KitActionButton(
            key: stockItemActionKey(StockItemActionKind.opening, _main),
            label: l10n.stockMoveReasonOpening,
            tonal: true,
            showProgress: false,
            onPressed: () => acts.enterOpening(_main),
          ),
        if (mayManage)
          KitActionButton(
            key: stockItemActionKey(StockItemActionKind.settings, _main),
            label: l10n.stockItemEditSettings,
            tonal: true,
            showProgress: false,
            onPressed: () => acts.editSettings(_main),
          ),
      ],
    );
  }
}
