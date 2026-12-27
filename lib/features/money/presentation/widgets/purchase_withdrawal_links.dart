// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/purchase.dart';
import 'purchases_sheet.dart' show showPurchaseDetail;

/// On a bill the app wrote that gave way to the supplier's invoice, and on the document that withdraws it: what happened,
/// and the way to the other two documents. Nothing on any other document.
class PurchaseWithdrawalLinks extends StatelessWidget {
  const PurchaseWithdrawalLinks({required this.workspaceId, required this.detail, required this.canDecide, super.key});

  final String workspaceId;
  final PurchaseDetail detail;

  /// Whether the person decides purchases, so that an invoice still waiting can be decided from its page.
  final bool canDecide;

  /// The way to the document [id], named by [title].
  Widget _way(BuildContext context, String id, String title, {Key? key}) => ListTile(
    key: key,
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => showPurchaseDetail(context, workspaceId, id, canDecide: canDecide),
  );

  @override
  Widget build(BuildContext context) {
    final by = detail.summary.withdrawal;
    if (by == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final day = by.date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          day == null
              ? l10n.purchaseWithdrawnAbout
              : l10n.purchaseWithdrawnAboutOn(appFormatOf(context).dates(DateShape.date).format(day)),
          key: const ValueKey('purchase-withdrawn-about'),
        ),
        _way(
          context,
          by.invoiceId,
          by.invoiceReference.isEmpty ? l10n.purchaseWithdrawnToInvoice : l10n.purchaseWithdrawnToInvoiceNumber(by.invoiceReference),
          key: const ValueKey('purchase-withdrawn-invoice'),
        ),
        if (detail.summary.withdraws)
          _way(context, by.billId, l10n.purchaseWithdrawnToBill, key: const ValueKey('purchase-withdrawn-bill'))
        else
          _way(context, by.id, l10n.purchaseWithdrawnToWithdrawal, key: const ValueKey('purchase-withdrawn-document')),
      ],
    );
  }
}
