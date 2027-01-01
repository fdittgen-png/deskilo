// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page that asks why something booked from a movement without a bill is undone, and undoes it. It stays open when the
// server refuses, with what was typed.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart' show BankColumnWidths;
import '../bank_labels.dart' show bankEntryName;
import 'bank_review_sending.dart';

/// What the undoing of an entry is sent with, and the page it opens over.
typedef BankEntryUndoing = ({BankImportCommands commands, BankReviewPage page});

/// Asks why [entry] of [line] is undone, and undoes it; the page it opened over is told once it is.
Future<void> showBankEntryUndo(
  BuildContext context, {
  required StoredBankLine line,
  required BankLineEntry entry,
  required BankEntryUndoing undoing,
}) => showTask<void>(
  context,
  size: TaskSize.beside,
  builder: (_) => _BankEntryUndo(line: line, entry: entry, undoing: undoing),
);

/// The page of [showBankEntryUndo].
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
      title: l10n.bankEntryUndoTitle(amount, bankEntryName(l10n, widget.entry, moneyIn: widget.line.isMoneyIn)),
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
