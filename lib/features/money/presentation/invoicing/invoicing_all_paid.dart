// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page Invoices when nothing is open any more: it says that every invoice is paid and leads to the paid ones.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../application/receivables.dart';

/// Whether every invoice among [receivables] is paid: at least one is, and none is open. [read] is false while the list
/// is not read completely: then nobody knows, and it is not said.
bool everyInvoicePaid(Iterable<Receivable> receivables, {required bool read}) =>
    read && receivables.any((r) => r.stage == ReceivableStage.paid) && !receivables.any((r) => r.isOutstanding);

/// "Every invoice is paid." and the button to the paid ones, in the place of the open invoices.
class InvoicingAllPaid extends StatelessWidget {
  const InvoicingAllPaid({super.key, required this.onShowPaid});

  /// Opens the list of the paid invoices.
  final VoidCallback onShowPaid;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        Text(context.l10n.invoicingAllPaid, key: const ValueKey('invoicing-all-paid'), textAlign: TextAlign.center),
        OutlinedButton(
          key: const ValueKey('invoicing-show-paid'),
          onPressed: onShowPaid,
          child: Text(context.l10n.invoicingShowPaid),
        ),
      ],
    ),
  );
}
