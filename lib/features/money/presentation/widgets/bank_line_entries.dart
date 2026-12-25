// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was booked from a movement without a bill or an invoice: the rows of its breakdown, each with its undo, and the
// page that asks why an entry is undone. That page stays open when the server refuses, with what was typed.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart' show BankColumnWidths;
import '../bank_labels.dart' show bankEntryName;
import 'bank_invoice_list.dart' show BankMovementFacts;
import 'bank_review_sending.dart';

/// What the undoing of an entry is sent with, and the page it opens over.
typedef BankEntryUndoing = ({BankImportCommands commands, BankReviewPage page});

/// The breakdown of [line], which carries entries and no invoice. Answers whether the person goes on with the rest of
/// the movement; not when they left, or undid an entry.
Future<bool> showBankLineEntries(BuildContext context, {required StoredBankLine line, required BankEntryUndoing undoing}) async =>
    await showAppDialog<bool>(context: context, builder: (_) => _BankEntriesDialog(line: line, undoing: undoing)) ?? false;

/// The dialog of [showBankLineEntries].
class _BankEntriesDialog extends StatelessWidget {
  const _BankEntriesDialog({required this.line, required this.undoing});

  final StoredBankLine line;
  final BankEntryUndoing undoing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    final left = line.isMoneyIn ? line.leftOnLineCents : line.leftCents;
    // Beside the entries stands something of its own to decide: a payment, or what is left.
    final goOn = left > 0
        ? l10n.bankReviewRemaining(money.formatMinor(left))
        : line.payments.isNotEmpty || line.status == BankLineStatus.recorded
        ? l10n.bankOutUndoPayment
        : null;
    return AlertDialog(
      title: Text(l10n.bankAllocationsTitle),
      content: SingleChildScrollView(
        child: Column(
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
    unawaited(
      showTask<void>(
        navigator.context,
        size: TaskSize.standard,
        builder: (_) => _BankEntryUndo(line: line, entry: entry, undoing: undoing),
      ),
    );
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
            title: Text('${bankEntryName(l10n, e)} · ${money.formatMinor(e.amountCents)}'),
            subtitle: Text(
              [
                format.dates(DateShape.date).format(e.day),
                if (e.vatPercent case final percent?) '${l10n.settingGroupVat} ${format.ratePercent(percent)}',
                if (e.by.isNotEmpty) e.by,
                if (e.note.isNotEmpty) e.note,
              ].join(' · '),
            ),
            trailing: undoing == null
                ? null
                : IconButton(
                    key: ValueKey('bank-entry-undo-${e.id}'),
                    tooltip: l10n.bankEntryUndoTooltip(bankEntryName(l10n, e)),
                    icon: const Icon(Icons.undo),
                    onPressed: () => _undo(context, e, undoing!),
                  ),
          ),
      ],
    );
  }
}

/// Asks why [entry] is undone and undoes it.
class _BankEntryUndo extends StatefulWidget {
  const _BankEntryUndo({required this.line, required this.entry, required this.undoing});

  final StoredBankLine line;
  final BankLineEntry entry;
  final BankEntryUndoing undoing;

  @override
  State<_BankEntryUndo> createState() => _BankEntryUndoState();
}

class _BankEntryUndoState extends State<_BankEntryUndo> with BankReviewSending<_BankEntryUndo> {
  final _reason = TextEditingController();

  /// One request id per reason: the same undoing sent again is done once.
  final _requestIds = <String, String>{};

  /// What is missing in the reason, in words.
  String? _error;

  /// The server said that a payment or the income of the movement needs this fee.
  bool _isNeeded = false;

  @override
  BankReviewPage get page => widget.undoing.page;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Future<BankLineStatus?> book() async {
    final reason = _reason.text.trim();
    try {
      return await widget.undoing.commands.unbook(
        widget.line,
        widget.entry,
        reason: reason,
        requestId: _requestIds.putIfAbsent(reason, newRequestId),
      );
    } on Object catch (e, st) {
      _isNeeded = bankEntryIsNeeded(e);
      Error.throwWithStackTrace(e, st);
    }
  }

  @override
  Future<BankLineStatus?> bookedStatus() async {
    final work = await page.readAgain();
    final now = work.items.where((i) => i.line.id == widget.line.id).firstOrNull?.line;
    return now != null && now.booked.entries.every((e) => e.id != widget.entry.id) ? now.status : null;
  }

  @override
  String bookedText({required bool waits}) => context.l10n.bankEntryUndone;

  /// Sends the undoing once a reason stands.
  void _submit() {
    final missing = _reason.text.trim().isEmpty;
    setState(() => _error = missing ? context.l10n.bankEntryUndoReasonRequired : null);
    if (!missing) unawaited(send());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final amount = appFormatOf(context).moneyIn(widget.line.currency).formatMinor(widget.entry.amountCents);
    return TaskChoice(
      title: l10n.bankEntryUndoTitle(amount, bankEntryName(l10n, widget.entry)),
      content: Column(
        key: const ValueKey('bank-entry-undo'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.bankEntryUndoBody),
          const FormGap.small(),
          AppTextField(
            key: const ValueKey('bank-entry-undo-reason'),
            controller: _reason,
            label: l10n.bankUndoReasonLabel,
            error: _error,
            maxLines: 2,
            maxLength: BankColumnWidths.unreconcileReason,
            enabled: sending == BankSending.no && !_isNeeded,
          ),
          if (_isNeeded)
            Semantics(
              liveRegion: true,
              child: Text(l10n.refusalBankFeeNeeded, key: const ValueKey('bank-entry-undo-needed')),
            )
          else
            ...sendingNotes(),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-entry-undo-cancel'),
          // Once it is refused for good the reason is of no more use: nobody is asked whether to throw it away.
          onPressed: () => _isNeeded ? Navigator.of(context).pop() : Navigator.of(context).maybePop(),
          child: Text(_isNeeded ? l10n.commonClose : l10n.commonCancel),
        ),
        if (!_isNeeded) sendingButton(key: 'bank-entry-undo-confirm', label: l10n.bankUndoConfirm, act: _submit),
      ],
    );
  }
}
