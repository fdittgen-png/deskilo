// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5282 -- the expense category a supplier bill is filed under, over the business's own categories (the ones
// `expense_category_resolve` accepts). Only while the business keeps its expense categories; otherwise there is no field
// and the bill names none. The category of the supplier's last bill is proposed, and follows the supplier until the person
// chooses one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/expense_category.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_providers.dart';
import '../expense_category_names.dart';
import '../screens/money_view_data.dart';

/// The category of [supplierId]'s last bill that named one still on offer; null for none. [purchases] newest first.
String? lastBillCategory(List<PurchaseSummary> purchases, String? supplierId, List<ExpenseCategory> active) {
  if (supplierId == null) return null;
  final offered = {for (final c in active) c.id};
  for (final p in purchases) {
    if (p.kind != PurchaseKind.bill || p.supplierId != supplierId || p.categoryId == null) continue;
    return offered.contains(p.categoryId) ? p.categoryId : null;
  }
  return null;
}

class PurchaseBillCategoryField extends ConsumerStatefulWidget {
  const PurchaseBillCategoryField({
    required this.workspaceId,
    required this.supplierId,
    required this.onChanged,
    super.key,
  });

  final String workspaceId;

  /// The supplier picked on the bill: its last bill's category is proposed.
  final String? supplierId;

  /// The category the bill is filed under; null for none.
  final ValueChanged<String?> onChanged;

  @override
  ConsumerState<PurchaseBillCategoryField> createState() => _PurchaseBillCategoryFieldState();
}

class _PurchaseBillCategoryFieldState extends ConsumerState<PurchaseBillCategoryField> {
  String? _value;

  /// The person chose: the supplier no longer moves the category.
  var _chosen = false;

  /// Bumped when a proposal lands, so the field shows it.
  var _proposed = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_propose());
  }

  @override
  void didUpdateWidget(PurchaseBillCategoryField old) {
    super.didUpdateWidget(old);
    if (old.supplierId != widget.supplierId) unawaited(_propose());
  }

  bool get _on => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.expenseCategories);

  Future<void> _propose() async {
    final supplier = widget.supplierId;
    if (_chosen || !_on) return;
    final String? proposal;
    try {
      proposal = lastBillCategory(
        await ref.read(purchasesProvider(widget.workspaceId).future),
        supplier,
        activeExpenseCategories(await ref.read(expenseCategoriesProvider(widget.workspaceId).future)),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the bill category was not proposed', error: e, stackTrace: st);
      return; // the person chooses one, or none
    }
    if (!mounted || _chosen || widget.supplierId != supplier || proposal == _value) return;
    setState(() {
      _value = proposal;
      _proposed++;
    });
    widget.onChanged(proposal);
  }

  @override
  Widget build(BuildContext context) {
    if (!MoneyViewData.gates(ref).expenseCategoriesOn) return const SizedBox.shrink();
    final l10n = context.l10n;
    ref.watch(purchasesProvider(widget.workspaceId)); // held while the proposal reads it
    final all = ref.watch(expenseCategoriesProvider(widget.workspaceId)).value;
    if (all == null) return const SizedBox.shrink();
    final active = activeExpenseCategories(all);
    if (active.isEmpty) return const SizedBox.shrink();
    return KeyedSubtree(
      key: ValueKey('purchase-category-proposed-$_proposed'),
      child: AppDropdownField<String?>(
        key: const ValueKey('purchase-category'),
        value: active.any((c) => c.id == _value) ? _value : null,
        label: l10n.purchaseBillOptional(l10n.moneyExpenseCategoryLabel),
        helper: !_chosen && _value != null ? l10n.purchaseBillCategoryProposed : null,
        items: [
          (null, l10n.purchaseBillNoCategory),
          for (final c in active) (c.id, expenseCategoryName(l10n, c)),
        ],
        onChanged: (v) {
          setState(() {
            _chosen = true;
            _value = v;
          });
          widget.onChanged(v);
        },
      ),
    );
  }
}
