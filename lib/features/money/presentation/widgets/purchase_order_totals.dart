// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a purchase order comes to as it is typed: the number of its lines, the total before VAT, the VAT and the total; the
// total alone where no line has a rate to pick. Beside the form on a wide page, after the fields on a narrow one.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import 'purchase_order_form.dart';

/// The totals of [form], following what is typed.
class PurchaseOrderTotals extends StatelessWidget {
  const PurchaseOrderTotals({required this.form, super.key});

  final PurchaseOrderForm form;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: form.changes,
    builder: (context, _, _) {
      final l10n = context.l10n;
      final format = appFormatOf(context);
      final money = format.moneyIn(form.currency);
      final draft = form.draft(format.locale);
      final texts = Theme.of(context).textTheme;
      Widget row(String label, int cents, TextStyle? style) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(money.formatMinor(cents), style: style),
          ],
        ),
      );
      return Column(
        key: const ValueKey('purchase-order-summary'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.purchaseOrderSummaryTitle, style: texts.titleMedium),
          const FormGap.small(),
          Text(l10n.purchaseOrderSummaryLines(draft.lines.length)),
          const FormGap.small(),
          if (form.asksAnyVat) ...[
            row(l10n.purchaseOrderSummaryNet, draft.netCents, texts.bodyLarge),
            row(l10n.purchaseOrderSummaryVat, draft.vatCents, texts.bodyLarge),
            const Divider(),
          ],
          row(l10n.purchasesTotal, draft.totalCents, texts.titleMedium),
        ],
      );
    },
  );
}
