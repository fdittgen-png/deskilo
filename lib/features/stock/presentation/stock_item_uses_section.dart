// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "What do you do with it?" in the form for goods: a row with a switch for each use. On a phone the fields of a use open
// under its row; where there is room the uses stand at the left and the fields at the right.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/item_group_params.dart';
import 'stock_item_form_at.dart';
import 'stock_item_form_fields.dart' show stockTrackingFixedText;
import 'stock_item_uses_draft.dart';

/// The name of [use], as its row says it.
String stockItemUseName(AppLocalizations l10n, StockItemUse use) => switch (use) {
  StockItemUse.keep => l10n.stockItemUseKeep,
  StockItemUse.lots => l10n.stockItemUseLots,
  StockItemUse.packs => l10n.stockItemUsePacks,
  StockItemUse.variants => l10n.stockItemUseVariants,
  StockItemUse.components => l10n.stockItemUseComponents,
};

/// What a save does to an item whose [use] was switched off.
String _offText(AppLocalizations l10n, StockItemUse use) => switch (use) {
  StockItemUse.keep => l10n.stockItemUseOffKeep,
  StockItemUse.lots => l10n.stockItemUseOffLots,
  StockItemUse.packs => l10n.stockItemUseOffPacks,
  StockItemUse.variants => l10n.stockItemUseOffVariants,
  StockItemUse.components => l10n.stockItemUseOffComponents,
};

/// The uses with their fields. [trade] are the rows for selling and buying, [home] the field of the home place.
class StockItemUsesSection extends StatelessWidget {
  const StockItemUsesSection({required this.uses, required this.trade, required this.home, required this.enabled, required this.refresh, this.opening, super.key});

  /// From this width on the fields stand beside the uses.
  static const _besideFrom = 560.0;

  final StockItemUsesDraft uses;
  final Widget trade;
  final List<Widget> home;
  final bool enabled;
  final VoidCallback refresh;

  /// Where the form opens; null for its start.
  final StockItemOpening? opening;

  /// The place of [use] in the form: around its fields while it has some, else around its switch.
  Widget _at(StockItemUse use, List<Widget> children) => StockItemFormAt(
    place: switch (use) {
      StockItemUse.keep => StockItemFormPlace.keep,
      StockItemUse.lots => StockItemFormPlace.lots,
      StockItemUse.packs => StockItemFormPlace.packs,
      StockItemUse.variants => StockItemFormPlace.variants,
      StockItemUse.components => StockItemFormPlace.components,
    },
    opening: opening,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final beside = box.maxWidth >= _besideFrom; // content-fit: the switches and one column of fields side by side
      final rows = [
        Text(context.l10n.stockItemUsesTitle, style: Theme.of(context).textTheme.titleMedium),
        trade,
        for (final use in uses.offered) ...[
          if (_fieldsOf(context, use) case final fields when fields.isNotEmpty) ...[
            _switch(context, use),
            if (!beside) _at(use, fields),
          ] else
            _at(use, [_switch(context, use)]),
        ],
      ];
      Widget column(List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
      if (!beside) return column(rows);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: column(rows)),
          const SizedBox(width: AppSpacing.lg),
          Expanded(flex: 3, child: column([
            for (final use in uses.offered)
              if (_fieldsOf(context, use) case final fields when fields.isNotEmpty) ...[
                Text(stockItemUseName(context.l10n, use), style: Theme.of(context).textTheme.titleSmall),
                _at(use, fields),
              ],
          ])),
        ],
      );
    },
  );

  /// The row of [use]: its switch, what switching it off does, and what the server refused about it.
  Widget _switch(BuildContext context, StockItemUse use) {
    final l10n = context.l10n;
    final on = uses.isOn(use);
    final refused = FormErrorsScope.maybeOf(context)?.errors[StockItemUsesDraft.refusedKey(use)];
    final fixed = use == StockItemUse.lots && uses.settings.config.hasMovements;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: ValueKey('stock-item-use-${use.name}'),
          contentPadding: EdgeInsets.zero,
          title: Text(stockItemUseName(l10n, use)),
          subtitle: _said(l10n, use),
          value: on,
          // what could not be read is unknown: it is not switched before it was
          onChanged: !enabled || fixed || uses.unread(use) != null ? null : (v) => uses.turn(use, on: v, refresh: refresh),
        ),
        if (refused != null)
          Text(refused, key: ValueKey('stock-item-use-${use.name}-refused'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        // while it is on, the line stands under the field itself
        if (use == StockItemUse.lots && !on) ...[
          if (fixed)
            Text(
              stockTrackingFixedText(l10n, appFormatOf(context), uses.settings.config.movedSince),
              key: const ValueKey('stock-item-tracking-fixed'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ?uses.lineUnder?.call(context, ItemGroupParam.tracking.wire),
        ],
      ],
    );
  }

  /// Under the name of [use]: what switching it off does to what is stored, and for the stock whether that makes the item a
  /// product or a service; null for nothing.
  Widget? _said(AppLocalizations l10n, StockItemUse use) {
    final on = uses.isOn(use);
    final said = [
      if (use == StockItemUse.keep) Text(on ? l10n.itemKindProduct : l10n.itemKindService, key: const ValueKey('stock-item-kind')),
      if (!on && uses.holds(use)) Text(_offText(l10n, use)),
    ];
    return said.isEmpty ? null : Column(crossAxisAlignment: CrossAxisAlignment.start, children: said);
  }

  /// The fields of [use] while it is on, or that something of it could not be read.
  List<Widget> _fieldsOf(BuildContext context, StockItemUse use) {
    if (uses.unread(use) ?? (uses.isOn(use) ? uses.unlisted(use) : null) case final failed?) {
      return [
        ReadFailureBanner(
          key: ValueKey('stock-item-form-${use.name}-failed'),
          error: failed.error,
          onRetry: () async {
            await failed.read();
            refresh();
          },
        ),
      ];
    }
    if (!uses.isOn(use)) return const [];
    return switch (use) {
      StockItemUse.keep => [...home, ?uses.lineUnder?.call(context, ItemGroupParam.homeZone.wire)],
      StockItemUse.lots => uses.settings.trackingFields(context, context.l10n, refresh),
      StockItemUse.packs => uses.settings.packFields(context, refresh),
      StockItemUse.variants => [
        const FormGap.small(),
        ...?uses.variants?.build(context, refresh),
        ...uses.settings.sizeCodeFields(context, refresh, sizeOf: (id) => uses.stored.variants.where((v) => v.id == id).firstOrNull?.label),
      ],
      StockItemUse.components => [const FormGap.small(), ...?uses.components?.build(context, refresh)],
    };
  }
}
