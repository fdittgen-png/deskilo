// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Says that an invoice was taken into a collective invoice, and leads there: the money is asked and recorded on it.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/order_collective.dart';

/// The words [said] of a page about [collective], with the button that opens it. A reader who may not open the collective
/// invoice reads that there is one, without a way to it.
class CollectiveInvoiceLine extends StatelessWidget {
  const CollectiveInvoiceLine({super.key, required this.collective, required this.said, required this.keys, required this.onOpen});

  final OrderCollective collective;

  /// The sentence for the number of the collective invoice, null when it did not arrive.
  final String Function(String? number) said;

  /// What the line stands on, before the key of its button (`order`, `quote-deposit`).
  final String keys;

  /// Leads to the collective invoice at the given address; null while no way may be taken.
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final open = onOpen;
    final number = collective.number;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Text(said(number)),
        if (collective.invoiceId case final id?)
          TextButton(
            key: ValueKey('$keys-collective-open'),
            onPressed: open == null ? null : () => open(Routes.invoice(id)),
            child: Text(number == null ? l10n.quoteConvertOpenInvoice : l10n.invoicePageTitle(number)),
          ),
      ],
    );
  }
}
