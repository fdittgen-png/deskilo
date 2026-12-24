// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What all lines of a supplier's bill come to, under them.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import 'purchase_bill_lines.dart';

/// The totals of [lines], following what is typed; the VAT only for a business that has it ([withVat]).
class PurchaseBillTotals extends StatelessWidget {
  const PurchaseBillTotals({required this.lines, required this.currency, required this.withVat, super.key});

  final List<BillLineEntry> lines;
  final String currency;
  final bool withVat;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([for (final l in lines) l.changes]),
    builder: (context, _) {
      final l10n = context.l10n;
      final format = appFormatOf(context);
      final money = format.moneyIn(currency);
      final gross = lines.fold(0, (sum, l) => sum + (l.grossCents(format, currency) ?? 0));
      final tax = lines.fold(0, (sum, l) => sum + (l.amounts(format, currency)?.taxCents ?? 0));
      return Wrap(
        key: const ValueKey('purchase-totals'),
        spacing: AppSpacing.md,
        children: [
          if (withVat) Text(l10n.labelWithValue(l10n.purchaseOrderSummaryVat, money.formatMinor(tax))),
          Text(l10n.labelWithValue(l10n.purchasesTotal, money.formatMinor(gross)), style: Theme.of(context).textTheme.titleSmall),
        ],
      );
    },
  );
}
