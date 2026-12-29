// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card "Made of" on an item's page: its components, how many can still be made, and the same for each variant.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../domain/item_composition.dart';
import '../domain/stock_registry.dart';
import '../domain/stock_variants.dart';
import '../providers/item_composition_providers.dart';
import '../providers/stock_item_providers.dart';
import 'item_composition_sheet.dart';
import 'item_composition_text.dart';
import 'stock_item_form_at.dart';
import 'stock_item_sections.dart';
import 'stock_item_use_sections.dart';
import 'stock_read_failed.dart';

/// What the item [row] is made of; the form opens for whoever [mayWrite].
class ItemCompositionSection extends ConsumerWidget {
  const ItemCompositionSection({super.key, required this.workspaceId, required this.row, required this.mayWrite, this.onChange});

  final String workspaceId;

  /// The item's own row of the registry.
  final StockRegistryRow row;
  final bool mayWrite;

  /// Opens the form for goods at the components; null for whoever may not change the stock.
  final void Function(StockItemFormPlace place)? onChange;

  /// Opens the form of what [target] names.
  void _edit(BuildContext context, WidgetRef ref, CompositionTarget target) =>
      unawaited(showItemCompositionSheet(context, workspaceId: workspaceId, item: row, target: target, saves: SavedTables(ref, const ['item_compositions'])));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final key = (workspaceId: workspaceId, itemId: row.itemId);
    final read = ref.watch(itemCompositionListProvider(key)).settledRead;
    final variants = ref.watch(stockItemVariantsProvider(key)).settled ?? const <StockVariant>[]; // empty-ok: their own card says a failed read
    final all = read.value;
    ItemComposition? of(String? variantId) => all?.where((c) => c.variantId == variantId).firstOrNull;
    final whole = of(null);
    final hasWhole = whole != null && whole.parts.isNotEmpty;
    final anything = all != null && all.any((c) => c.parts.isNotEmpty);
    final heading = Theme.of(context).textTheme.titleSmall;
    return StockItemSection(
      key: const ValueKey('stock-item-section-composition'),
      title: l10n.itemCompositionTitle,
      helpAnchor: MoneyHelpAnchor.moneyStockComposition,
      lines: [
        if (read.error case final error? when all == null)
          StockReadFailed(keyName: 'item-composition', error: error, onRetry: () => ref.invalidate(itemCompositionListProvider(key)))
        else if (all == null)
          const LinearProgressIndicator()
        else ...[
          if (anything && variants.isNotEmpty) Text(l10n.itemCompositionWhole, style: heading),
          if (hasWhole)
            _CompositionLines(composition: whole)
          else
            Text(l10n.itemCompositionNone, key: const ValueKey('item-composition-none')),
          if (anything || mayWrite)
            for (final v in variants)
              _VariantComposition(
                key: ValueKey('item-composition-variant-${v.id}'),
                variant: v,
                own: of(v.id),
                onEdit: mayWrite ? () => _edit(context, ref, (variant: v, read: of(v.id), fallsBack: hasWhole)) : null,
              ),
        ],
      ],
      actions: [
        if (mayWrite && all != null)
          // the form asks for the right to the stock: whoever holds only the one to the services has the sheet
          if (onChange case final change?)
            StockItemChangeButton(place: StockItemFormPlace.components, of: l10n.itemCompositionTitle, onChange: change)
          else
            KitActionButton(
              key: const ValueKey('item-composition-edit'),
              label: l10n.itemCompositionEdit,
              tonal: true,
              showProgress: false,
              onPressed: () async => _edit(context, ref, (variant: null, read: whole, fallsBack: false)),
            ),
      ],
    );
  }
}

/// What one [variant] is made of: its [own] components, else those of the whole item.
class _VariantComposition extends StatelessWidget {
  const _VariantComposition({super.key, required this.variant, required this.own, required this.onEdit});

  final StockVariant variant;
  final ItemComposition? own;

  /// Opens its form; null for a reader.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(variant.label, style: Theme.of(context).textTheme.titleSmall),
        if (own case final own? when own.parts.isNotEmpty)
          _CompositionLines(composition: own)
        else
          Text(context.l10n.itemCompositionAsItem),
        if (onEdit case final edit?)
          TextButton(
            key: ValueKey('item-composition-edit-${variant.id}'),
            onPressed: edit,
            child: Text(context.l10n.itemCompositionEdit),
          ),
      ],
    ),
  );
}

/// The components of one composition and, for whoever may see the stock, how many can still be made.
class _CompositionLines extends StatelessWidget {
  const _CompositionLines({required this.composition});

  final ItemComposition composition;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final of = composition.variantId ?? 'item';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in composition.parts)
          StockItemLine(
            key: ValueKey('item-composition-part-$of-${p.itemId}-${p.variantId}'),
            title: compositionPartName(p),
            subtitle: compositionPartAmount(context, p),
          ),
        if (composition.enoughSaid)
          Text(
            switch (composition.enoughFor) {
              final count? => l10n.itemCompositionEnough(appFormatOf(context).shownQuantity(ExactQuantity.parse('$count'))),
              null => l10n.itemCompositionEnoughUnknown,
            },
            key: ValueKey('item-composition-enough-$of'),
          ),
      ],
    );
  }
}
