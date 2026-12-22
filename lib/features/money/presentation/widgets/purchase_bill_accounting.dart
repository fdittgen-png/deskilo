// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier bill is for and where its cost belongs: the accounting section of the bill dialog.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/purchase.dart';
import 'purchase_bill_category_field.dart';
import 'purchase_labels.dart';
import 'purchase_place_field.dart';

/// What the section holds: the purpose's stored word, the place and the expense category.
typedef BillAccounting = ({String purpose, PurchasePlace? place, String? categoryId});

/// The purpose, the place and the expense category of a bill. A choice tells the dialog all three, which keeps them.
class PurchaseBillAccounting extends StatefulWidget {
  const PurchaseBillAccounting({
    required this.workspaceId,
    required this.supplierId,
    required this.initial,
    required this.onChanged,
    super.key,
  });

  final String workspaceId;

  /// The bill's supplier, whose last bill proposes the category; null until one is picked.
  final String? supplierId;

  /// What the section starts with.
  final BillAccounting initial;
  final ValueChanged<BillAccounting> onChanged;

  @override
  State<PurchaseBillAccounting> createState() => _PurchaseBillAccountingState();
}

class _PurchaseBillAccountingState extends State<PurchaseBillAccounting> {
  late BillAccounting _now = widget.initial;

  /// Keeps [next] and tells it: the fields draw their own choice, so nothing is rebuilt.
  void _tell(BillAccounting next) => widget.onChanged(_now = next);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormSection(
      title: l10n.purchaseBillSectionAccounting,
      children: [
        // in plain words; no tax class or useful life is asked of whoever submits
        AppDropdownField<String>(
          key: const ValueKey('purchase-purpose'),
          value: _now.purpose,
          label: l10n.purchasesPurpose,
          items: [for (final p in PurchasePurpose.values) (p.wire, purchasePurposeLabel(l10n, p))],
          onChanged: (v) => _tell((purpose: v ?? _now.purpose, place: _now.place, categoryId: _now.categoryId)),
        ),
        const FormGap(),
        PurchasePlaceField(
          fieldKey: 'purchase-place',
          workspaceId: widget.workspaceId,
          value: _now.place,
          // recorder-key-exempt: a data callback; the field is keyed.
          onChanged: (p) => _tell((purpose: _now.purpose, place: p, categoryId: _now.categoryId)),
        ),
        const FormGap(),
        PurchaseBillCategoryField(
          workspaceId: widget.workspaceId,
          supplierId: widget.supplierId,
          // recorder-key-exempt: a data callback; the dropdown is keyed.
          onChanged: (c) => _tell((purpose: _now.purpose, place: _now.place, categoryId: c)),
        ),
      ],
    );
  }
}
