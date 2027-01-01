// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';

/// What a public body asks for on its invoice, behind a switch: Chorus Pro refuses a deposit without an engagement number
/// or a service code. A member is not a mairie, so the two fields appear only when the buyer is a public body.
class InvoicePublicBuyerFields extends StatelessWidget {
  const InvoicePublicBuyerFields({
    super.key,
    required this.on,
    required this.onChanged,
    required this.purchaseOrder,
    required this.buyerReference,
  });

  /// Whether the buyer is a public body.
  final bool on;
  final ValueChanged<bool> onChanged;
  final TextEditingController purchaseOrder;
  final TextEditingController buyerReference;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('invoice-form-public-buyer'),
          contentPadding: EdgeInsets.zero,
          value: on,
          onChanged: onChanged,
          title: Text(l10n.invoicePublicBuyer, style: Theme.of(context).textTheme.bodyMedium),
        ),
        if (on) ...[
          AppTextField(
            key: const ValueKey('invoice-form-purchase-order'),
            controller: purchaseOrder,
            label: l10n.invoicePurchaseOrder,
            helper: l10n.invoicePurchaseOrderHint,
          ),
          const FormGap(),
          AppTextField(
            key: const ValueKey('invoice-form-buyer-reference'),
            controller: buyerReference,
            label: l10n.invoiceBuyerReference,
            helper: l10n.invoiceBuyerReferenceHint,
          ),
        ],
      ],
    );
  }
}
