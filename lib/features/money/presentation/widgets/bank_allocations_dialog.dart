// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the money of a movement in went, shown before anything is undone:
// each invoice it paid, as a link, and what is still credit. The undo is a
// button of its own and asks its reason in the dialog it always had.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';

/// What the person does next: opens the invoice [invoiceId], or undoes the
/// match when it is null.
typedef BankAllocationsNext = ({String? invoiceId});

/// Shows where the money of [line] went; [canUndo] offers the undo. Null when
/// the person only looked.
Future<BankAllocationsNext?> showBankAllocationsDialog(
  BuildContext context,
  StoredBankLine line, {
  required bool canUndo,
}) => showAppDialog<BankAllocationsNext>(
  context: context,
  builder: (_) => _BankAllocationsDialog(line: line, canUndo: canUndo),
);

class _BankAllocationsDialog extends StatelessWidget {
  const _BankAllocationsDialog({required this.line, required this.canUndo});

  final StoredBankLine line;

  /// A match that awaits its approval is rejected there, not undone here.
  final bool canUndo;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    final date = appFormatOf(context).dates(DateShape.date);
    final credit = line.creditLeftCents ?? 0;
    // The day of the part, what the invoice still owes, and whether the part stands yet.
    String about(BankAllocation a) => [
      if (a.day case final day?) date.format(day),
      if (a.stillDueCents > 0) l10n.assignPaymentRowCaptionNoDate(money.formatMinor(a.stillDueCents)),
      if (a.pending) l10n.assignPaymentPending,
    ].join(' · ');
    return AlertDialog(
      title: Text(l10n.bankAllocationsTitle),
      content: SingleChildScrollView(
        child: Column(
          key: const ValueKey('bank-allocations'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.bankAllocationsReceived(money.formatMinor(line.amountCents), date.format(line.valueDate))),
            const FormGap.small(),
            for (final (i, a) in line.allocations.indexed)
              ListTile(
                key: ValueKey('bank-allocation-$i-${a.invoiceId}'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text('${a.number} · ${money.formatMinor(a.amountCents)}'),
                subtitle: Text(about(a)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pop<BankAllocationsNext>((invoiceId: a.invoiceId)),
              ),
            const FormGap.small(),
            Text(
              credit > 0 ? l10n.assignPaymentStays(money.formatMinor(credit)) : l10n.assignPaymentStaysNone,
              key: const ValueKey('bank-allocations-credit'),
            ),
            if (line.spentElsewhereCents > 0)
              Text(
                l10n.bankAllocationsElsewhere(money.formatMinor(line.spentElsewhereCents)),
                key: const ValueKey('bank-allocations-elsewhere'),
              ),
          ],
        ),
      ),
      actions: [
        if (canUndo)
          TextButton(
            key: const ValueKey('bank-allocations-undo'),
            onPressed: () => Navigator.of(context).pop<BankAllocationsNext>((invoiceId: null)),
            // A line attached to a declared payment is detached: the payment keeps its invoices.
            child: Text(line.declaredPayment == null ? l10n.bankUnmatchConfirm : l10n.bankDetachConfirm),
          ),
        FilledButton(
          key: const ValueKey('bank-allocations-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}
