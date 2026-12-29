// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The variant of a line of a purchase order: asked beside the item as soon as the item has some in use.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/line_variant.dart';
import '../../providers/item_variants_provider.dart';
import 'purchase_order_form.dart';

/// Which variant of its item line [index] of [form] orders; nothing for an item without variants. It may stay open: the line then says
/// that it is asked at the receipt. A variant out of use is shown on the line that has it.
class PurchaseOrderVariantField extends ConsumerWidget {
  const PurchaseOrderVariantField({required this.form, required this.index, required this.refresh, super.key});

  final PurchaseOrderForm form;
  final int index;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = form.itemIds[index];
    if (item == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final read = form.variantsOffered(index);
    final error = read.isLoading ? null : read.error;
    final said = form.variants[index];
    final offered = read.settled ?? const <LineVariant>[]; // empty-ok: a failed read is told under the field
    final kept = said.keptId != null && !offered.any((v) => v.id == said.keptId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (form.asksVariant(index)) ...[
          const FormGap.small(),
          AppDropdownField<String?>(
            key: ValueKey('purchase-order-variant-$index'),
            fieldKey: 'variant-$index',
            label: l10n.stockPutAwayVariant,
            value: said.id,
            helper: said.id == null
                ? l10n.purchaseOrderVariantLater
                : (kept && said.id == said.keptId && read.settled != null ? l10n.purchaseOrderVariantGone : null),
            items: [
              (null, l10n.purchaseOrderVariantOpen),
              if (kept) (said.keptId, said.keptName.isEmpty ? l10n.stockPutAwayVariant : said.keptName),
              for (final v in offered) (v.id, v.label),
            ],
            onChanged: (id) {
              form.pickVariant(index, id);
              refresh();
            },
          ),
        ],
        if (error != null)
          ReadFailureBanner(
            error: error,
            onRetry: () => ref.invalidate(itemVariantsProvider((workspaceId: form.workspaceId, itemId: item))),
          ),
      ],
    );
  }
}
