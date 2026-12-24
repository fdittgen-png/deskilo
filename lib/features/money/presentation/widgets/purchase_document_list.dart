// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The documents of the purchases sheet, one row each, narrowed to one expense category when the person chooses one.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/purchase.dart';
import 'purchase_category_filter.dart';
import 'purchase_labels.dart';
import 'purchase_tax_button.dart';

/// The purchases sheet's list of [purchases], with the category filter above it. Used by the purchases sheet once
/// its read answered; a row opens its document through [onOpen].
class PurchaseDocumentList extends ConsumerStatefulWidget {
  const PurchaseDocumentList({
    required this.workspaceId,
    required this.purchases,
    required this.onOpen,
    super.key,
  });

  final String workspaceId;

  /// Every document the person may read, newest first.
  final List<PurchaseSummary> purchases;

  /// Opens the document of that id.
  final ValueChanged<String> onOpen;

  @override
  ConsumerState<PurchaseDocumentList> createState() => _PurchaseDocumentListState();
}

class _PurchaseDocumentListState extends ConsumerState<PurchaseDocumentList> {
  /// The category the person narrowed the list to; null for every document.
  String? _category;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = purchasesInCategory(widget.purchases, purchaseCategoryShown(ref, widget.workspaceId, _category));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.purchases.isNotEmpty)
          PurchaseCategoryFilter(
            workspaceId: widget.workspaceId,
            value: _category,
            // recorder-key-exempt: a data callback; the filter's dropdown is keyed.
            onChanged: (c) => setState(() => _category = c),
            padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
          ),
        if (widget.purchases.isEmpty) Text(l10n.purchasesEmpty),
        // A category with no document yet says so, rather than an empty space under the filter.
        if (widget.purchases.isNotEmpty && shown.isEmpty) Text(l10n.purchaseCategoryNone),
        for (final p in shown) ...[
          ListTile(
            key: ValueKey('purchase-${p.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              p.reference.isEmpty
                  ? purchaseKindLabel(l10n, p.kind)
                  : '${purchaseKindLabel(l10n, p.kind)} · ${p.reference}',
            ),
            subtitle: Text(
              [
                purchaseStateLabel(l10n, p.state, wire: p.stateWire),
                if (p.category.isNotEmpty) p.category,
              ].join(' · '),
            ),
            trailing: Text(appFormatOf(context).moneyIn(p.currency).formatMinor(p.grossCents)),
            onTap: () => widget.onOpen(p.id),
          ),
          if (p.taxMissing)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PurchaseTaxButton(workspaceId: widget.workspaceId, purchaseId: p.id, approved: p.state == PurchaseState.approved),
            ),
        ],
      ],
    );
  }
}
