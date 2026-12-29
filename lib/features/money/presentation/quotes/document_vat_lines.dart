// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What VAT is in the total of a quote's or an order's page, as its revision froze it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceVatTotal, uncl5305ReverseCharge, uncl5305UnionGoods;
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_quote.dart' show QuoteTotals;

/// Under a total: the net, then the VAT of each rate, or that there is none and why. Nothing for totals without a VAT
/// breakdown.
class DocumentVatLines extends StatelessWidget {
  const DocumentVatLines({super.key, required this.totals});

  final QuoteTotals totals;

  @override
  Widget build(BuildContext context) {
    if (totals.vatTotals.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final money = personalFormatOf(context).moneyNamed(totals.currency);
    final quiet = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final taxed = totals.vatTotals.where((t) => t.vatCents != 0);
    // two untaxed groups may have one reason: it is said once
    final untaxed = {for (final t in totals.vatTotals) if (t.vatCents == 0) _noVatReason(l10n, t)};
    return Column(
      key: const ValueKey('document-vat'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.quoteNetSoFar(money.formatMinor(totals.netCents)), style: quiet),
        for (final t in taxed)
          Text(
            l10n.documentVatRateLine(appFormatOf(context).ratePercent(t.percent), money.formatMinor(t.vatCents)),
            style: quiet,
          ),
        for (final reason in untaxed) Text(l10n.documentNoVatLine(reason), style: quiet),
      ],
    );
  }
}

/// Why [total] carries no VAT: the reason frozen with it, else what its category (UNCL5305) says.
String _noVatReason(AppLocalizations l10n, InvoiceVatTotal total) {
  if (total.exemptionReason.isNotEmpty) return total.exemptionReason;
  return switch (total.category) {
    uncl5305ReverseCharge => l10n.documentNoVatReverseCharge,
    uncl5305UnionGoods => l10n.documentNoVatUnionGoods,
    'G' => l10n.documentNoVatExport,
    'O' => l10n.documentNoVatNotSubject,
    'E' => l10n.documentNoVatExempt,
    _ => l10n.documentNoVatZeroRate,
  };
}
