// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 checkpoint 4b -- the last two ends of a movement, each one choice in a
// dialog: which provider's payout money in is the arrival of (L6), suggested
// when one alone is expected within the matching window and always confirmed
// by the person; and what a movement set aside is, with its note (L8); #5285
// the other side of a transfer between own accounts, the first proposed line
// chosen. None records anything in the books, and each dialog says so. #5286
// the payment out money in brought back, with the reason it came back: the
// one dialog whose confirmation undoes payments, and it says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/bank_statement_providers.dart';
import '../bank_labels.dart';

/// #5136 L6 -- the payout [line] is the arrival of; null when none is chosen.
Future<PayoutCandidate?> showBankPayoutDialog(BuildContext context, StoredBankLine line) =>
    showAppDialog<PayoutCandidate>(context: context, builder: (_) => _BankPayoutDialog(line: line));

class _BankPayoutDialog extends ConsumerStatefulWidget {
  const _BankPayoutDialog({required this.line});

  final StoredBankLine line;

  @override
  ConsumerState<_BankPayoutDialog> createState() => _BankPayoutDialogState();
}

class _BankPayoutDialogState extends ConsumerState<_BankPayoutDialog> {
  late final int _window = ref.read(bankImportSettingsProvider).matchWindowDays;
  late final _suggested = suggestedPayout(
    widget.line.payoutCandidates,
    valueDate: widget.line.valueDate,
    windowDays: _window,
  );
  late String? _id = _suggested?.id;

  PayoutCandidate? get _choice => widget.line.payoutCandidates.where((p) => p.id == _id).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    String what(PayoutCandidate p) {
      final arrives = p.arrivalDate;
      final line = arrives == null ? p.reference : l10n.bankPayoutLine(p.reference, day.format(arrives));
      return identical(p, _suggested) ? '$line · ${l10n.bankPayoutSuggested(_window)}' : line;
    }

    return AlertDialog(
      title: Text(l10n.bankPayoutTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.bankPayoutBody),
            const FormGap.small(),
            RadioGroup<String>(
              key: const ValueKey('bank-payout-group'),
              groupValue: _id,
              onChanged: (v) => setState(() => _id = v),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in widget.line.payoutCandidates)
                    RadioListTile<String>(
                      key: ValueKey('bank-payout-${p.id}'),
                      value: p.id,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${bankPayoutProviderLabel(p.provider)} · ${money.formatMinor(p.amountCents)}',
                      ),
                      subtitle: Text(what(p)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-payout-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('bank-payout-confirm'),
          onPressed: _choice == null ? null : () => Navigator.of(context).pop(_choice),
          child: Text(l10n.bankPayoutConfirm),
        ),
      ],
    );
  }
}

/// #5136 L8 -- what a movement set aside is, and its note.
typedef BankSetAsideChoice = ({BankSetAsideKind kind, String note});

/// #5136 L8 -- asks what a movement set aside is; null when the person keeps it.
Future<BankSetAsideChoice?> showBankSetAsideDialog(BuildContext context) =>
    showAppDialog<BankSetAsideChoice>(context: context, builder: (_) => const _BankSetAsideDialog());

class _BankSetAsideDialog extends StatefulWidget {
  const _BankSetAsideDialog();

  @override
  State<_BankSetAsideDialog> createState() => _BankSetAsideDialogState();
}

class _BankSetAsideDialogState extends State<_BankSetAsideDialog> {
  final _note = TextEditingController();
  BankSetAsideKind _kind = BankSetAsideKind.bankFee;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final note = _note.text.trim();
    if (_kind == BankSetAsideKind.other && note.isEmpty) {
      setState(() => _error = context.l10n.bankSetAsideNoteRequired);
      return;
    }
    Navigator.of(context).pop<BankSetAsideChoice>((kind: _kind, note: note));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.bankSetAsideTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.bankSetAsideBody),
            const FormGap.small(),
            AppDropdownField<BankSetAsideKind>(
              key: const ValueKey('bank-set-aside-kind'),
              label: l10n.bankSetAsideKindLabel,
              value: _kind,
              items: [for (final k in BankSetAsideKind.chosen) (k, bankSetAsideKindLabel(l10n, k))],
              onChanged: (k) => setState(() {
                _kind = k ?? _kind;
                _error = null;
              }),
            ),
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('bank-set-aside-note'),
              controller: _note,
              label: l10n.bankSetAsideNoteLabel,
              error: _error,
              maxLines: 2,
              maxLength: bankSetAsideNoteWidth,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-set-aside-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('bank-set-aside-confirm'),
          onPressed: _submit,
          child: Text(l10n.bankSetAsideAction),
        ),
      ],
    );
  }
}

/// #5285 -- the person's answer to a proposed transfer between own accounts:
/// [other] the line chosen as the other side, or null to decide otherwise.
typedef BankPairChoice = ({BankPairLine? other});

/// #5285 -- proposes the lines of the other accounts that could be the other
/// side of [line], the first one chosen; null when the person keeps it.
Future<BankPairChoice?> showBankPairDialog(BuildContext context, StoredBankLine line) =>
    showAppDialog<BankPairChoice>(context: context, builder: (_) => _BankPairDialog(line: line));

class _BankPairDialog extends StatefulWidget {
  const _BankPairDialog({required this.line});

  final StoredBankLine line;

  @override
  State<_BankPairDialog> createState() => _BankPairDialogState();
}

class _BankPairDialogState extends State<_BankPairDialog> {
  late String? _id = widget.line.pairCandidates.firstOrNull?.id;

  BankPairLine? get _choice => widget.line.pairCandidates.where((p) => p.id == _id).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    return AlertDialog(
      title: Text(l10n.bankPairTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.bankPairBody),
            const FormGap.small(),
            RadioGroup<String>(
              key: const ValueKey('bank-pair-group'),
              groupValue: _id,
              onChanged: (v) => setState(() => _id = v),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in widget.line.pairCandidates)
                    RadioListTile<String>(
                      key: ValueKey('bank-pair-${p.id}'),
                      value: p.id,
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.bankPairLine(p.account, day.format(p.valueDate))),
                      subtitle: Text(
                        [money.formatMinor(p.amountCents), if (p.counterpartyName.isNotEmpty) p.counterpartyName]
                            .join(' · '),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-pair-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const ValueKey('bank-pair-else'),
          onPressed: () => Navigator.of(context).pop<BankPairChoice>((other: null)),
          child: Text(l10n.bankPairElse),
        ),
        FilledButton(
          key: const ValueKey('bank-pair-confirm'),
          onPressed: _choice == null ? null : () => Navigator.of(context).pop<BankPairChoice>((other: _choice)),
          child: Text(l10n.bankPairConfirm),
        ),
      ],
    );
  }
}

/// #5286 -- the person's answer to a proposed return: [original] the payment
/// out chosen as the one that came back, with [reason], or null to decide
/// otherwise.
typedef BankReturnChoice = ({BankPairLine? original, String reason});

/// #5286 -- proposes the payments out of its account that money in [line]
/// could bring back, the first one chosen; null when the person keeps it.
Future<BankReturnChoice?> showBankReturnDialog(BuildContext context, StoredBankLine line) =>
    showAppDialog<BankReturnChoice>(context: context, builder: (_) => _BankReturnDialog(line: line));

class _BankReturnDialog extends StatefulWidget {
  const _BankReturnDialog({required this.line});

  final StoredBankLine line;

  @override
  State<_BankReturnDialog> createState() => _BankReturnDialogState();
}

class _BankReturnDialogState extends State<_BankReturnDialog> {
  final _reason = TextEditingController();
  late String? _id = widget.line.returnCandidates.firstOrNull?.id;
  String? _error;

  BankPairLine? get _choice => widget.line.returnCandidates.where((p) => p.id == _id).firstOrNull;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = context.l10n.bankReturnReasonRequired);
      return;
    }
    Navigator.of(context).pop<BankReturnChoice>((original: _choice, reason: reason));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    return AlertDialog(
      title: Text(l10n.bankReturnTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.bankReturnBody),
            const FormGap.small(),
            RadioGroup<String>(
              key: const ValueKey('bank-return-group'),
              groupValue: _id,
              onChanged: (v) => setState(() => _id = v),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in widget.line.returnCandidates)
                    RadioListTile<String>(
                      key: ValueKey('bank-return-${p.id}'),
                      value: p.id,
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.bankReturnLine(day.format(p.valueDate))),
                      subtitle: Text(
                        [money.formatMinor(p.amountCents), if (p.counterpartyName.isNotEmpty) p.counterpartyName]
                            .join(' · '),
                      ),
                    ),
                ],
              ),
            ),
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('bank-return-reason'),
              controller: _reason,
              label: l10n.bankReturnReasonLabel,
              error: _error,
              maxLines: 2,
              maxLength: bankSetAsideNoteWidth,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-return-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        TextButton(
          key: const ValueKey('bank-return-else'),
          onPressed: () => Navigator.of(context).pop<BankReturnChoice>((original: null, reason: '')),
          child: Text(l10n.bankPairElse),
        ),
        FilledButton(
          key: const ValueKey('bank-return-confirm'),
          onPressed: _choice == null ? null : _confirm,
          child: Text(l10n.bankReturnConfirm),
        ),
      ],
    );
  }
}
