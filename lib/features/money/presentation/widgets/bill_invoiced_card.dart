// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charges of a month that are on an invoice of their own, such as a rental that was invoiced before its customer became
// a member. The month does not count them, and the card says so.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import 'bill_view_cards.dart' show BillLine;

/// Shows [entries], each with the invoice it is on, apart from what the month's balance counts.
class BillInvoicedCard extends StatelessWidget {
  const BillInvoicedCard({super.key, required this.entries, required this.money});

  /// The charges on an invoice of their own; every one names it.
  final List<LedgerEntry> entries;

  /// Writes an amount in the business's currency.
  final String Function(int cents) money;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('bill-invoiced-separately'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.billInvoicedSeparately, style: theme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(l10n.billInvoicedSeparatelyHint, style: theme.bodySmall),
            const SizedBox(height: AppSpacing.xs),
            for (final entry in entries)
              BillLine(
                label: entry.description.isEmpty ? l10n.eventTypeServiceCharge : entry.description,
                detail: l10n.billOnInvoiceNumber(entry.ownInvoiceNumber ?? ''),
                // no minus: the month does not take it off
                value: money(entry.amountCents),
              ),
          ],
        ),
      ),
    );
  }
}
