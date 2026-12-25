// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the money of a movement in went, shown before anything is undone:
// each invoice it paid, as a link, and what is still credit. A movement that
// paid one invoice whole is undone by a button of its own; one that paid
// several is undone invoice by invoice. Either asks its reason next. Beside
// them stands what was booked from the movement, each entry with its own undo.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';
import 'bank_entry_undo.dart' show BankEntryUndoing;
import 'bank_line_entries.dart';
import 'bank_spread_parts.dart' show bankPartName;

/// What the person does next: opens an invoice, undoes the match of the whole
/// movement or what it paid on one invoice, or matches what is still free.
enum BankAllocationsStep { openInvoice, undoLine, undoPart, matchRest }

/// The [step] chosen, and the [invoiceId] it is about (null for the movement).
typedef BankAllocationsNext = ({BankAllocationsStep step, String? invoiceId});

/// Shows where the money of [line] went; [canUndo] offers the undo, and [undoing] is what an entry booked from the
/// movement is undone with. Null when the person only looked, or undid an entry.
Future<BankAllocationsNext?> showBankAllocationsDialog(
  BuildContext context,
  StoredBankLine line, {
  required bool canUndo,
  BankEntryUndoing? undoing,
}) => showAppDialog<BankAllocationsNext>(
  context: context,
  builder: (_) => _BankAllocationsDialog(line: line, canUndo: canUndo, undoing: undoing),
);

/// The dialog of [showBankAllocationsDialog].
class _BankAllocationsDialog extends StatelessWidget {
  const _BankAllocationsDialog({required this.line, required this.canUndo, this.undoing});

  final StoredBankLine line;

  /// A match that awaits its approval is rejected there, not undone here.
  final bool canUndo;

  /// What an entry is undone with; null leaves the entries to read.
  final BankEntryUndoing? undoing;

  /// Part of the money is free, so the movement may still pay another invoice.
  bool get _hasRest => line.status == BankLineStatus.recorded && line.declaredPayment == null;

  /// The undo is asked part by part: the movement paid several invoices, or one of them and has a rest.
  /// A line attached to a declared payment is detached whole.
  bool get _undoesParts => canUndo && line.declaredPayment == null && (line.allocations.length > 1 || _hasRest);

  /// Whether part [i] carries the undo of its invoice. An invoice paid twice, by the payment and by its credit, is
  /// undone whole, so only its last part does; a part awaiting approval is rejected there.
  bool _undoesAt(int i) {
    final part = line.allocations[i];
    return _undoesParts &&
        !part.pending &&
        line.allocations.lastIndexWhere((a) => a.invoiceId == part.invoiceId) == i;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    final date = appFormatOf(context).dates(DateShape.date);
    final credit = line.creditLeftCents ?? 0;
    void next(BankAllocationsStep step, [String? invoiceId]) =>
        Navigator.of(context).pop<BankAllocationsNext>((step: step, invoiceId: invoiceId));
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
                title: Text('${line.isSpread ? bankPartName(a.customer, a.number) : a.number} · ${money.formatMinor(a.amountCents)}'),
                subtitle: Text(about(a)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_undoesAt(i))
                      IconButton(
                        key: ValueKey('bank-allocation-undo-${a.invoiceId}'),
                        tooltip: l10n.bankUndoPartTooltip(a.number),
                        icon: const Icon(Icons.undo),
                        onPressed: () => next(BankAllocationsStep.undoPart, a.invoiceId),
                      ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => next(BankAllocationsStep.openInvoice, a.invoiceId),
              ),
            if (line.booked.entries.isNotEmpty) BankEntryRows(line: line, undoing: canUndo ? undoing : null),
            const FormGap.small(),
            Text(
              line.leftOnLineCents > 0
                  ? l10n.bankSpreadRestFree(money.formatMinor(line.leftOnLineCents))
                  : credit > 0 ? l10n.assignPaymentStays(money.formatMinor(credit)) : l10n.assignPaymentStaysNone,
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
        if (_hasRest)
          TextButton(
            key: const ValueKey('bank-allocations-match'),
            onPressed: () => next(BankAllocationsStep.matchRest),
            child: Text(line.isSpread ? l10n.bankReviewAdd : l10n.bankReviewRemaining(money.formatMinor(credit))),
          ),
        if (canUndo && !_undoesParts)
          TextButton(
            key: const ValueKey('bank-allocations-undo'),
            onPressed: () => next(BankAllocationsStep.undoLine),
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
