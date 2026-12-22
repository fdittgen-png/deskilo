// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 — what a bill line bought: a catalogue item of the space, how many
// of it and in what unit. Offered while the purchase figures are on; the
// bill dialog reads the choice through [onChanged].
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../providers/money_providers.dart';
import 'line_unit_picker.dart';

/// The item, quantity and unit of a bill line, as typed: [itemId] null
/// buys no item.
typedef PurchaseItemEntry = ({String? itemId, String quantity, String unit});

class PurchaseItemFields extends ConsumerStatefulWidget {
  const PurchaseItemFields({
    super.key,
    required this.workspaceId,
    required this.onChanged,
    this.initial = (itemId: null, quantity: '', unit: ''),
  });

  /// The business whose units the line picks from (#4471).
  final String workspaceId;

  final ValueChanged<PurchaseItemEntry> onChanged;

  /// What the fields hold when they are first shown.
  final PurchaseItemEntry initial;

  @override
  ConsumerState<PurchaseItemFields> createState() => _PurchaseItemFieldsState();
}

class _PurchaseItemFieldsState extends ConsumerState<PurchaseItemFields> {
  late final _quantity = TextEditingController(text: widget.initial.quantity);
  late String _unit = widget.initial.unit;
  late String? _itemId = widget.initial.itemId;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  void _report() => widget.onChanged((
    itemId: _itemId,
    quantity: _quantity.text,
    unit: _unit,
  ));

  @override
  Widget build(BuildContext context) {
    final on = featureOn(
      ref.watch(enabledFeatureKeysProvider),
      purchaseAnalyticsKey,
      byDefault: false,
    );
    if (!on) return const SizedBox.shrink();
    final l10n = context.l10n;
    final itemsRead = ref.watch(servicesProvider);
    // #3680 — the choices are offered only from a list that was read.
    final standIn = ReadsAnswer.of([itemsRead]).standIn(
      onRetry: () => ref.invalidate(servicesProvider),
    );
    if (standIn != null) return standIn;
    final items = itemsRead.requireValue;
    return Column(
      // #3782 — the form kit's gap between every field.
      spacing: AppSpacing.md,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppDropdownField<String?>(
          key: const ValueKey('purchase-item'),
          label: l10n.purchasesItem,
          value: _itemId,
          items: [(null, l10n.purchasesNoItem), for (final i in items) (i.id, i.name)],
          onChanged: (v) {
            setState(() => _itemId = v);
            _report();
          },
        ),
        if (_itemId != null) ...[
          AppTextField(
            key: const ValueKey('purchase-quantity'),
            // #4065 — the bill form's summary moves the focus here.
            fieldKey: 'quantity',
            controller: _quantity,
            label: l10n.purchasesQuantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => _report(),
          ),
          // #4471 — the unit is one of the business's units of measure, never typed.
          LineUnitPicker(use: LineUnitUse.buy, 
            key: const ValueKey('purchase-unit'),
            workspaceId: widget.workspaceId,
            value: _unit,
            label: l10n.purchasesUnit,
            onChanged: (code) {
              setState(() => _unit = code);
              _report();
            },
          ),
        ],
      ],
    );
  }
}
