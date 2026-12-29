// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Parts of the form for goods that hold no state of their own: the two switches that say what an item is for, the
// sentences about what the first movement fixes, and the barcode with what is said about it.
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/scan/gs1.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/stock_config.dart';
import 'stock_item_form_at.dart';

/// What stands under the unit an item is counted in: that it stays from the first movement on, and since [moved] why it
/// does.
String stockUnitFixedText(AppLocalizations l10n, AppFormat format, DateTime? moved) =>
    moved == null ? l10n.stockItemFixedOnceMoved : l10n.stockItemUnitStays(format.date(moved));

/// The same under how the goods of an item are told apart (lots, expiry).
String stockTrackingFixedText(AppLocalizations l10n, AppFormat format, DateTime? moved) =>
    moved == null ? l10n.stockItemFixedOnceMoved : l10n.stockItemTrackingStays(format.date(moved));

/// "I sell this" and "I buy this": one per row on a phone, side by side in a wider window. A switch without its
/// callback is shown and cannot be moved. While it is bought, the unit it is bought in stands under them.
class StockItemUses extends StatelessWidget {
  const StockItemUses({required this.sold, required this.bought, required this.onSold, required this.onBought, required this.boughtIn, this.opening, super.key});

  final bool sold;
  final bool bought;
  final ValueChanged<bool>? onSold;
  final ValueChanged<bool>? onBought;

  /// The field of the unit it is bought in, shown while it is bought.
  final Widget boughtIn;

  /// Where the form opens; selling is found here only while it is off, else at its price, and buying at its unit.
  final StockItemOpening? opening;

  @override
  Widget build(BuildContext context) {
    final selling = SwitchListTile(
      key: const ValueKey('stock-item-form-sold'),
      contentPadding: EdgeInsets.zero,
      title: Text(context.l10n.stockEditSellable),
      value: sold,
      onChanged: onSold,
    );
    final buying = SwitchListTile(
      key: const ValueKey('stock-item-form-bought'),
      contentPadding: EdgeInsets.zero,
      title: Text(context.l10n.stockEditPurchasable),
      value: bought,
      onChanged: onBought,
    );
    Widget at(StockItemFormPlace place, Widget child) => StockItemFormAt(place: place, opening: opening, child: child);
    final switches = FieldPair(
      stackedOnPhone: true,
      first: sold ? selling : at(StockItemFormPlace.sell, selling),
      second: bought ? buying : at(StockItemFormPlace.buy, buying),
    );
    if (!bought) return switches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [switches, const FormGap.small(), at(StockItemFormPlace.buy, boughtIn), const FormGap.small()],
    );
  }
}

/// The barcode of the item, with a hint where its last digit does not fit the others, and the way to the item that has
/// the code already.
class StockItemBarcodeField extends StatelessWidget {
  const StockItemBarcodeField({
    required this.controller,
    required this.fieldKey,
    required this.enabled,
    required this.onChanged,
    this.holder,
    this.onOpenHolder,
    super.key,
  });

  final TextEditingController controller;
  final String fieldKey;
  final bool enabled;

  /// Called at every change, so that the hint follows what is typed.
  final VoidCallback onChanged;

  /// The item the code was refused for; null while none was.
  final StockCodeHolder? holder;

  /// Opens an item over the form; null where there is no way to it.
  final Future<void> Function(String itemId)? onOpenHolder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final field = AppTextField(
      key: const ValueKey('stock-new-item-barcode'),
      controller: controller,
      fieldKey: fieldKey,
      label: l10n.stockItemNewBarcode,
      // a hint only: a business may number its goods with codes of its own of that length
      helper: classifyGoodsCode(controller.text).kind == GoodsCodeKind.misread ? l10n.stockItemCodeCheckHint : null,
      enabled: enabled,
      onChanged: (_) => onChanged(),
    );
    final holder = this.holder, open = onOpenHolder;
    if (holder == null || open == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        field,
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('stock-item-form-open-holder'),
            onPressed: () => unawaited(open(holder.id)),
            child: Text(l10n.setupStepOpenScreen, semanticsLabel: l10n.labelWithValue(l10n.setupStepOpenScreen, holder.name)),
          ),
        ),
      ],
    );
  }
}
