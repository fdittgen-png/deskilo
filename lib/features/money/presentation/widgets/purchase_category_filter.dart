// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The purchase list narrowed to one expense category, only while the business keeps its expense categories. The
// choice offers every category of the business, retired ones included: a bill filed before a category was retired is
// still found under it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../providers/purchase_providers.dart';
import '../expense_category_names.dart';
import '../screens/money_view_data.dart';

/// The category filter above a purchase list. Used by the purchases sheet and the purchases table; nothing while the
/// categories are off, not read, or there are none.
class PurchaseCategoryFilter extends ConsumerWidget {
  const PurchaseCategoryFilter({
    required this.workspaceId,
    required this.value,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  /// The room around the field, only while it is shown: a list without the filter keeps its layout.
  final EdgeInsetsGeometry padding;

  final String workspaceId;

  /// The category the list is narrowed to; null shows every purchase.
  final String? value;

  /// The category chosen; null for every purchase.
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!MoneyViewData.gates(ref).expenseCategoriesOn) return const SizedBox.shrink();
    final all = ref.watch(expenseCategoriesProvider(workspaceId)).value;
    if (all == null || all.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final field = AppDropdownField<String?>(
      key: const ValueKey('purchase-category-filter'),
      // A category no longer listed (deleted under the choice) falls back to every purchase rather than an empty list.
      value: all.any((c) => c.id == value) ? value : null,
      label: l10n.moneyExpenseCategoryLabel,
      items: [
        (null, l10n.purchaseCategoryAll),
        for (final c in all) (c.id, expenseCategoryName(l10n, c)),
      ],
      onChanged: onChanged,
    );
    return Padding(padding: padding, child: field);
  }
}

/// The category [value] still narrows the list of [workspaceId] to: null (every purchase) while the categories are
/// off or not read, or when [value] is no longer one of them, so the list never hides what the filter does not show.
String? purchaseCategoryShown(WidgetRef ref, String workspaceId, String? value) {
  if (value == null || !MoneyViewData.gates(ref).expenseCategoriesOn) return null;
  final all = ref.watch(expenseCategoriesProvider(workspaceId)).value;
  return all != null && all.any((c) => c.id == value) ? value : null;
}
