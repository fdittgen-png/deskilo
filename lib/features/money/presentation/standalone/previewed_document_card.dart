// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4405 -- a previewed document as a card: each line with its exact quantity
// and unit, the tax and the total, as the server answered. The standalone
// invoice and the conversion of an accepted quote show the same card.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../domain/invoice_line_text.dart' show lineQuantityText, rentalLineText;
import '../../domain/previewed_document.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../report_strings_l10n.dart' show reportStringsOf;
import 'line_no_vat_reason.dart';

/// What the server would freeze: each line with its exact quantity and unit,
/// the tax and the total, as it answered. A business that charges no VAT reads the total alone.
class PreviewedDocumentCard extends ConsumerWidget {
  const PreviewedDocumentCard({super.key, required this.preview, this.buyer});

  final PreviewedDocument preview;

  /// Whom the document is made out to, above its lines; null where the page says it already.
  final Widget? buyer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final chargesVat = ref.watch(businessChargesVatProvider);
    final format = appFormatOf(context).moneyNamed(preview.currency);
    final net = preview.vatTotals.fold<int>(0, (s, t) => s + t.netCents);
    final tax = preview.vatTotals.fold<int>(0, (s, t) => s + t.vatCents);
    return Card(
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (buyer case final buyer?) ...[buyer, const Divider()],
            for (final line in preview.lines)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_lineWords(context, line)),
                          if (lineNoVatReason(l, line, chargesVat: chargesVat) case final reason?)
                            Text(reason, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    Text(format.formatMinor(line.exactFacts?.amounts.netMinor ?? line.amountCents)),
                  ],
                ),
              ),
            const Divider(),
            if (chargesVat || tax != 0) ...[
              _row(l.standaloneInvoicePreviewNet, format.formatMinor(net)),
              _row(l.standaloneInvoicePreviewTax, format.formatMinor(tax)),
            ],
            _row(l.standaloneInvoicePreviewTotal, format.formatMinor(preview.totalCents), bold: true),
          ],
        ),
      ),
    );
  }

  /// What [line] bills and how much of it; a rental in the person's own language and clock.
  String _lineWords(BuildContext context, InvoiceLine line) {
    if (line.commercial case CommercialLineV1(:final reservationChargeId) when reservationChargeId.isNotEmpty) {
      final strings = reportStringsOf(context.l10n, formatLocale: appFormatOf(context).locale);
      return '${rentalLineText(strings, line.text) ?? line.label} · ${lineQuantityText(strings, line)}';
    }
    // what a deposit takes off names its invoice, and a part paid in advance its day and rate; a quantity says nothing of it
    if (line.deductsDeposit || line.restatesPaidPart) return line.label;
    return '${line.label} · ${withoutEmptyDecimals(line.quantityText ?? '')} ${line.exactFacts?.unit.label ?? ''}';
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(value, style: bold ? const TextStyle().strong : null),
      ],
    ),
  );
}
