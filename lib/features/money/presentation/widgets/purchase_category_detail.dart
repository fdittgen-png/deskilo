// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The expense category of a purchase in its detail, only while the business keeps its expense categories. A draft
// bill, for who may capture bills, changes it there (the category alone); any other document shows its name.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/expense_category.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_providers.dart';
import '../expense_category_names.dart';
import '../screens/money_view_data.dart';

/// The category line of [detail] in the purchase detail. Used by the purchase detail sheet and page; nothing while
/// the categories are off or not read.
class PurchaseCategoryDetail extends ConsumerStatefulWidget {
  const PurchaseCategoryDetail({
    required this.workspaceId,
    required this.detail,
    required this.canCapture,
    super.key,
  });

  final String workspaceId;

  /// The document as the server last read it; its revision guards a change.
  final PurchaseDetail detail;

  /// Whether the person holds managePurchases: only then is a draft bill's category offered to change. The server
  /// decides again on the save.
  final bool canCapture;

  @override
  ConsumerState<PurchaseCategoryDetail> createState() => _PurchaseCategoryDetailState();
}

class _PurchaseCategoryDetailState extends ConsumerState<PurchaseCategoryDetail> {
  /// Minted per chosen category: the same choice retried after a lost answer is the same save, another choice is a
  /// new one.
  String _requestId = newRequestId();
  String? _requestFor;

  /// A save is under way: the field is held until it answers, so a second choice cannot race the first.
  var _saving = false;

  /// Files the draft under [categoryId] and reads the document and the list again; a refusal is said in a snack bar
  /// and the field keeps what the server holds.
  Future<void> _change(String? categoryId) async {
    if (categoryId == widget.detail.summary.categoryId) return;
    if (_requestFor != categoryId) {
      _requestFor = categoryId;
      _requestId = newRequestId();
    }
    setState(() => _saving = true);
    final key = (workspaceId: widget.workspaceId, purchaseId: widget.detail.summary.id);
    await runGuarded(
      context,
      domain: 'money',
      message: 'bill category change failed',
      requestId: _requestId,
      errorText: context.l10n.purchaseCategoryNotChanged,
      action: () => ref
          .read(purchaseCommandProvider)
          .changeBillCategory(
            widget.workspaceId,
            _requestId,
            PurchaseBillCategoryChange(detail: widget.detail, categoryId: categoryId),
          ),
    );
    // Read again whatever the answer: a refusal for a stale revision means another save came first.
    ref
      ..invalidate(purchaseDetailProvider(key))
      ..invalidate(purchasesProvider(widget.workspaceId));
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!MoneyViewData.gates(ref).expenseCategoriesOn) return const SizedBox.shrink();
    final all = ref.watch(expenseCategoriesProvider(widget.workspaceId)).value;
    if (all == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final s = widget.detail.summary;
    final current = _categoryOf(all, s.categoryId);
    if (!widget.canCapture || !mayChangeBillCategory(widget.detail)) {
      // The category's name as the member reads it; the server's own words for one this list no longer has.
      final name = current != null
          ? expenseCategoryName(l10n, current)
          : s.category.isNotEmpty
          ? s.category
          : l10n.purchaseBillNoCategory;
      return Text(
        l10n.labelWithValue(l10n.moneyExpenseCategoryLabel, name),
        key: const ValueKey('purchase-category-shown'),
      );
    }
    // A draft keeps a category retired since (the server accepts it held); a new pick is an active one.
    final offered = [
      ...activeExpenseCategories(all),
      if (current != null && current.retired) current,
    ];
    return Padding(
      // the field's label stands on its upper edge: room between it and the line above
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: AppDropdownField<String?>(
        key: const ValueKey('purchase-category-change'),
        value: current?.id,
        label: l10n.moneyExpenseCategoryLabel,
        items: [
          (null, l10n.purchaseBillNoCategory),
          for (final c in offered) (c.id, expenseCategoryName(l10n, c)),
        ],
        onChanged: _saving ? null : _change,
      ),
    );
  }
}

/// The category [id] names among [all]; null for none or one not listed.
ExpenseCategory? _categoryOf(List<ExpenseCategory> all, String? id) {
  if (id == null) return null;
  for (final c in all) {
    if (c.id == id) return c;
  }
  return null;
}
