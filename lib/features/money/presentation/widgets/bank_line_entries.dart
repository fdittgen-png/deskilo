// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was booked from a movement without a bill or an invoice: the rows of its breakdown, each with its undo
// (bank_entry_undo.dart).
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/bank/bank_records.dart';
import '../bank_labels.dart' show bankEntryName;
import 'bank_entry_undo.dart';
import 'bank_invoice_list.dart' show BankMovementFacts;

/// The breakdown of [line], which carries entries and no invoice. Answers whether the person goes on with the rest of
/// the movement; not when they left, or undid an entry.
Future<bool> showBankLineEntries(BuildContext context, {required StoredBankLine line, required BankEntryUndoing undoing}) async =>
    await showTask<bool>(
      context,
      size: TaskSize.beside,
      builder: (_) => _BankEntriesStep(line: line, undoing: undoing),
    ) ??
    false;

/// The step of [showBankLineEntries].
class _BankEntriesStep extends StatelessWidget {
  const _BankEntriesStep({required this.line, required this.undoing});

  final StoredBankLine line;
  final BankEntryUndoing undoing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    final left = switch (line) {
      _ when !line.isMoneyIn => line.leftCents,
      _ when line.tillMoney.carries => line.leftBesideTillCents,
      _ => line.leftOnLineCents,
    };
    // Beside the entries stands something of its own to decide: a payment, or what is left.
    final goOn = left > 0
        ? l10n.bankReviewRemaining(money.formatMinor(left))
        : line.tillMoney.carries
        ? l10n.bankTillDepositUndo
        : line.payments.isNotEmpty || line.status == BankLineStatus.recorded
        ? l10n.bankOutUndoPayment
        : null;
    return TaskChoice(
      title: l10n.bankAllocationsTitle,
      content: Column(
        key: const ValueKey('bank-entries'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: line),
          const FormGap.small(),
          for (final p in line.payments)
            ListTile(
              key: ValueKey('bank-entries-payment-${p.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${p.payee} · ${money.formatMinor(p.amountCents)}'),
              subtitle: p.reference.isEmpty ? null : Text(p.reference),
            ),
          BankEntryRows(line: line, undoing: undoing),
        ],
      ),
      actions: [
        if (goOn != null)
          TextButton(
            key: const ValueKey('bank-entries-go-on'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(goOn),
          ),
        FilledButton(
          key: const ValueKey('bank-entries-close'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}

/// The entries of [line] in a breakdown, each with its undo; without [undoing] they are there to read.
class BankEntryRows extends StatelessWidget {
  const BankEntryRows({required this.line, required this.undoing, super.key});

  final StoredBankLine line;
  final BankEntryUndoing? undoing;

  /// Leaves the breakdown for the undo of [entry]: what the breakdown shows is no longer true after it.
  void _undo(BuildContext context, BankLineEntry entry, BankEntryUndoing undoing) {
    final navigator = Navigator.of(context)..pop();
    unawaited(showBankEntryUndo(navigator.context, line: line, entry: entry, undoing: undoing));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(line.currency);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in line.booked.entries)
          ListTile(
            key: ValueKey('bank-entry-${e.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text('${bankEntryName(l10n, e, moneyIn: line.isMoneyIn)} · ${money.formatMinor(e.amountCents)}'),
            subtitle: Text(
              [
                format.dates(DateShape.date).format(e.day),
                if (e.vatPercent case final percent?)
                  l10n.documentVatRateLine(format.ratePercent(percent), money.formatMinor(e.taxCents)),
                if (e.by.isNotEmpty) e.by,
                if (e.note.isNotEmpty) e.note,
              ].join(' · '),
            ),
            trailing: undoing == null
                ? null
                : IconButton(
                    key: ValueKey('bank-entry-undo-${e.id}'),
                    tooltip: l10n.bankEntryUndoTooltip(bankEntryName(l10n, e, moneyIn: line.isMoneyIn)),
                    icon: const Icon(Icons.undo),
                    onPressed: () => _undo(context, e, undoing!),
                  ),
          ),
      ],
    );
  }
}
