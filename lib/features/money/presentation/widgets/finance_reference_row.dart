// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5212 — on an invoice still to pay, Me shows the reference the payer quotes
// with a transfer, the one frozen when the invoice was issued (#5209), and
// copies it in one tap, without opening the PDF. Shown in groups of four for
// reading; copied without spaces, as a bank's form takes it. Nothing at all
// when the host answers no reference (an older invoice, an older host).
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/copy_value.dart';
import '../../domain/finance_invoice.dart';

/// The reference to quote for [invoice], with its copy action; empty when
/// there is none to quote.
class FinanceReferenceRow extends StatelessWidget {
  const FinanceReferenceRow(this.invoice, {super.key});

  final FinanceInvoice invoice;

  /// [reference] in groups of four characters, as a payment slip prints it.
  static String grouped(String reference) => [
    for (var i = 0; i < reference.length; i += 4)
      reference.substring(i, i + 4 > reference.length ? reference.length : i + 4),
  ].join(' ');

  @override
  Widget build(BuildContext context) {
    final reference = invoice.referenceToQuote;
    if (reference == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Row(
      key: ValueKey('finances-reference-${invoice.id}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            context.l10n.financesReferenceToQuote(grouped(reference)),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        CopyValueButton(
          key: ValueKey('finances-reference-copy-${invoice.id}'),
          value: reference,
        ),
      ],
    );
  }
}
