// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the person's decision on one movement: whether a movement that
// resembles another statement's is a duplicate; which payment reported as
// made a movement out reconciles, and why that reconciliation is undone. Each
// is one choice or one value, a dialog; which invoice money in settles is a
// form, a task (bank_match_task.dart).
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart';

/// Whether a movement that resembles another statement's is a duplicate
/// (true), a second genuine movement (false), or undecided (null).
Future<bool?> showBankReviewDialog(BuildContext context) => showAppDialog<bool>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.bankReviewTitle),
      content: Text(l10n.bankReviewBody),
      actions: [
        TextButton(
          key: const ValueKey('bank-review-duplicate'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.bankReviewDuplicate),
        ),
        FilledButton(
          key: const ValueKey('bank-review-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.bankReviewKeep),
        ),
      ],
    );
  },
);

/// The reported payment a movement out reconciles; null when none is
/// chosen.
Future<String?> showBankOutDialog(BuildContext context, StoredBankLine line) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => _BankOutDialog(line: line),
    );

class _BankOutDialog extends StatefulWidget {
  const _BankOutDialog({required this.line});

  final StoredBankLine line;

  @override
  State<_BankOutDialog> createState() => _BankOutDialogState();
}

class _BankOutDialogState extends State<_BankOutDialog> {
  late String? _id = widget.line.outgoingCandidates.length == 1
      ? widget.line.outgoingCandidates.single.id
      : null;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    final candidates = widget.line.outgoingCandidates;
    return AlertDialog(
      title: Text(l10n.bankOutTitle),
      content: SingleChildScrollView(
        child: candidates.isEmpty
            ? Text(l10n.bankOutNone, key: const ValueKey('bank-out-none'))
            : RadioGroup<String>(
                key: const ValueKey('bank-out-group'),
                groupValue: _id,
                onChanged: (v) => setState(() => _id = v),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final c in candidates)
                      RadioListTile<String>(
                        key: ValueKey('bank-out-${c.id}'),
                        value: c.id,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${c.payee} · ${money.formatMinor(c.amountCents)}'),
                        subtitle: Text(
                          c.reference.isEmpty
                              ? day.format(c.paidOn)
                              : '${day.format(c.paidOn)} · ${c.reference}',
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-out-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('bank-out-confirm'),
          onPressed: _id == null ? null : () => Navigator.of(context).pop(_id),
          child: Text(l10n.bankMatchConfirm),
        ),
      ],
    );
  }
}

/// Why the reconciliation of a movement out is undone (or, with [ofMatch],
/// the match of a movement in); null when the person keeps it.
Future<String?> showBankUndoDialog(
  BuildContext context, {
  bool ofMatch = false,
}) => showAppDialog<String>(
  context: context,
  builder: (_) => _BankUndoDialog(ofMatch: ofMatch),
);

class _BankUndoDialog extends StatefulWidget {
  const _BankUndoDialog({required this.ofMatch});

  /// Money in: the words are those of a match, not of a reconciliation.
  final bool ofMatch;

  @override
  State<_BankUndoDialog> createState() => _BankUndoDialogState();
}

class _BankUndoDialogState extends State<_BankUndoDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      final l10n = context.l10n;
      setState(
        () => _error = widget.ofMatch
            ? l10n.bankUnmatchReasonRequired
            : l10n.bankUndoReasonRequired,
      );
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.ofMatch ? l10n.bankUnmatchTitle : l10n.bankUndoTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.ofMatch ? l10n.bankUnmatchBody : l10n.bankUndoBody),
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('bank-undo-reason'),
              controller: _reason,
              label: l10n.bankUndoReasonLabel,
              error: _error,
              maxLines: 2,
              maxLength: BankColumnWidths.unreconcileReason,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-undo-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('bank-undo-confirm'),
          onPressed: _submit,
          child: Text(
            widget.ofMatch ? l10n.bankUnmatchConfirm : l10n.bankUndoConfirm,
          ),
        ),
      ],
    );
  }
}
