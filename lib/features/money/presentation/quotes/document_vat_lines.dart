// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What VAT is in the total of a quote's or an order's page, as its revision froze it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceVatTotal, uncl5305ReverseCharge, uncl5305UnionGoods;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_quote.dart' show QuoteTotals;
import '../../providers/credit_providers.dart' show businessNoVatProvider;

/// Under a total: the net, then the VAT of each rate, or that there is none and why. Nothing for totals without a VAT
/// breakdown. A business that charges no VAT reads only that it does not apply, in its own sentence if it has one.
class DocumentVatLines extends ConsumerWidget {
  const DocumentVatLines({super.key, required this.totals});

  final QuoteTotals totals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (totals.vatTotals.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final money = personalFormatOf(context).moneyNamed(totals.currency);
    final quiet = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    if (ref.watch(businessNoVatProvider) case final without? when _plainlyUntaxed(totals)) {
      final reason = totals.vatTotals.first.exemptionReason;
      final said = reason.isNotEmpty ? reason : without.wording;
      return Text(said.isEmpty ? l10n.documentVatNotApplicable : said, key: const ValueKey('document-vat'), style: quiet);
    }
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

/// Whether [totals] has no VAT because of the business alone: a document frozen with a reason of its customer, such as a
/// reverse charge, or while the business still charged VAT, keeps what it says.
bool _plainlyUntaxed(QuoteTotals totals) =>
    totals.vatTotals.every((t) => t.vatCents == 0 && (t.category == 'E' || t.category == 'O'));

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
