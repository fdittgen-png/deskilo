// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts the pages of a delivered invoice share: why it was refused, its lines as the seller wrote them, and the lines whose
// VAT rate this business does not have.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/linked_invoice.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_providers.dart';
import 'purchase_bill_lines.dart';

/// Why the invoice was not taken over, read out as soon as it stands there.
class LinkedInvoiceRefusalText extends StatelessWidget {
  const LinkedInvoiceRefusalText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      key: const ValueKey('linked-invoice-refused'),
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

/// The lines of [entry] with their amounts and rates, and its total; nothing in it is typed.
class LinkedInvoiceLines extends StatelessWidget {
  const LinkedInvoiceLines({required this.entry, super.key});

  final LinkedInvoiceEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(entry.document.currency);
    return Column(
      key: const ValueKey('linked-invoice-lines'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        for (final l in entry.lines)
          Text(factLine(l10n, [if (l.text.isNotEmpty) l.text, money.formatMinor(l.grossCents), format.ratePercent(l.vatPercent)])),
        if (entry.document.netCents case final net?) Text(l10n.labelWithValue(l10n.eInvoiceDraftNet, money.formatMinor(net))),
        if (entry.document.taxCents case final tax?) Text(l10n.labelWithValue(l10n.eInvoiceDraftTax, money.formatMinor(tax))),
        Text(
          l10n.labelWithValue(l10n.purchasesGross, money.formatMinor(entry.document.grossCents)),
          key: const ValueKey('linked-invoice-gross'),
        ),
      ],
    );
  }
}

/// Names each delivered line of [lines] whose VAT rate this business does not have, or that states its VAT without a rate. Its
/// amounts stay the seller's.
class LinkedInvoiceUnknownRates extends ConsumerWidget {
  const LinkedInvoiceUnknownRates({required this.lines, required this.currency, super.key});

  final List<BillLineEntry> lines;

  /// The currency of the invoice.
  final String currency;

  /// What the line [l] is called: its words, else its place on the invoice.
  String _nameOf(BillLineEntry l, int index) => l.description.text.isEmpty ? '${index + 1}' : l.description.text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rates = ref.watch(vatRatesProvider).value; // empty-ok: until the rates are read none is called unknown
    if (rates == null || !ref.watch(businessChargesVatProvider)) return const SizedBox.shrink();
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, l) in lines.indexed)
          if (l.isDelivered)
            if (l.percent == null && l.sentTaxCents != null)
              Text(
                context.l10n.linkedInvoiceTaxWithoutRate(_nameOf(l, i), format.moneyIn(currency).formatMinor(l.sentTaxCents!)),
                key: ValueKey('linked-tax-without-rate-$i'),
              )
            else if (l.percent case final percent? when percent != 0 && !rates.any((r) => r.active && r.percent == percent))
              Text(
                context.l10n.linkedInvoiceRateUnknown(_nameOf(l, i), format.ratePercent(percent)),
                key: ValueKey('linked-rate-unknown-$i'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
      ],
    );
  }
}
