// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 — what a bill line bought: a catalogue item of the space, how many
// of it and in what unit. Offered while the purchase figures are on; the
// bill dialog reads the choice from the entry they share.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/item_offer.dart';
import '../../providers/money_providers.dart';
import 'line_unit_picker.dart';
import 'purchase_bill_lines.dart' show billLineKey;

/// The item, quantity and unit of a bill line, as typed: [itemId] null
/// buys no item.
typedef PurchaseItemEntry = ({String? itemId, String quantity, String unit});

class PurchaseItemFields extends ConsumerStatefulWidget {
  const PurchaseItemFields({
    super.key,
    required this.workspaceId,
    required this.entry,
    this.index = 0,
  });

  /// Which line of the bill the fields belong to; the first keeps the plain keys.
  final int index;

  /// The business whose units the line picks from (#4471).
  final String workspaceId;

  /// What the fields show and write; the bill dialog writes it too, when the accepted quantity is taken.
  final ValueNotifier<PurchaseItemEntry> entry;

  @override
  ConsumerState<PurchaseItemFields> createState() => _PurchaseItemFieldsState();
}

class _PurchaseItemFieldsState extends ConsumerState<PurchaseItemFields> {
  late final _quantity = TextEditingController(text: widget.entry.value.quantity);

  @override
  void initState() {
    super.initState();
    widget.entry.addListener(_show);
  }

  @override
  void dispose() {
    widget.entry.removeListener(_show);
    _quantity.dispose();
    super.dispose();
  }

  /// Shows the entry as it now stands. A quantity typed here is in its field already: its cursor stays where it is.
  void _show() {
    final entry = widget.entry.value;
    if (_quantity.text != entry.quantity) _quantity.text = entry.quantity;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final on = featureOn(
      ref.watch(enabledFeatureKeysProvider),
      purchaseAnalyticsKey,
      byDefault: false,
    );
    if (!on) return const SizedBox.shrink();
    final l10n = context.l10n;
    final (:itemId, :quantity, :unit) = widget.entry.value;
    final itemsRead = ref.watch(servicesProvider);
    // #3680 — the choices are offered only from a list that was read.
    final standIn = ReadsAnswer.settled([itemsRead]).standIn(
      onRetry: () => ref.invalidate(servicesProvider),
    );
    if (standIn != null) return standIn;
    final items = itemsRead.requireValue;
    final gone = ItemOffer.leftPurchase(items, itemId);
    final itemField = AppDropdownField<String?>(
      key: ValueKey(billLineKey('purchase-item', widget.index)),
      label: l10n.purchasesItem,
      value: itemId,
      helper: gone ? l10n.lineItemNotBought : null,
      items: [
        (null, l10n.purchasesNoItem),
        // the item the line has already stays its choice, also when it is no longer bought
        if (gone) (itemId, items.where((i) => i.id == itemId).firstOrNull?.name ?? l10n.lineItemNotBought),
        for (final i in ItemOffer.toBuy(items)) (i.id, i.name),
      ],
      onChanged: (v) => widget.entry.value = (itemId: v, quantity: quantity, unit: unit),
    );
    return Column(
      // #3782 — the form kit's gap between every field.
      spacing: AppSpacing.md,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        itemField,
        if (itemId != null) ...[
          AppTextField(
            key: ValueKey(billLineKey('purchase-quantity', widget.index)),
            // #4065 — the bill form's summary moves the focus here.
            fieldKey: billLineKey('quantity', widget.index),
            controller: _quantity,
            label: l10n.purchasesQuantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (text) => widget.entry.value = (itemId: itemId, quantity: text, unit: unit),
          ),
          // #4471 — the unit is one of the business's units of measure, never typed.
          LineUnitPicker(use: LineUnitUse.buy, 
            key: ValueKey(billLineKey('purchase-unit', widget.index)),
            workspaceId: widget.workspaceId,
            value: unit,
            label: l10n.purchasesUnit,
            onChanged: (code) => widget.entry.value = (itemId: itemId, quantity: quantity, unit: code),
          ),
        ],
      ],
    );
  }
}
