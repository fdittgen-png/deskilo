// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 checkpoint 4b -- the last two ends of a movement, each one choice in a
// dialog: which provider's payout money in is the arrival of (L6), suggested
// when one alone is expected within the matching window and always confirmed
// by the person; and what a movement set aside is, with its note (L8); #5285
// the other side of a transfer between own accounts, the first proposed line
// chosen. None records anything in the books, and each dialog says so.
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
import '../../providers/recorded_bank_lines.dart' show BankMovementWords;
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

/// Asks what a movement set aside is; null when the person keeps it. [note]: what was typed about it so far, which the
/// dialog goes on writing in.
Future<BankSetAsideChoice?> showBankSetAsideDialog(BuildContext context, {TextEditingController? note}) =>
    showAppDialog<BankSetAsideChoice>(context: context, builder: (_) => _BankSetAsideDialog(note: note));

class _BankSetAsideDialog extends StatefulWidget {
  const _BankSetAsideDialog({this.note});

  /// The note of the page the dialog opens over; null for one of its own.
  final TextEditingController? note;

  @override
  State<_BankSetAsideDialog> createState() => _BankSetAsideDialogState();
}

class _BankSetAsideDialogState extends State<_BankSetAsideDialog> {
  late final _note = widget.note ?? TextEditingController();
  // It keeps the movement in the list of what is to do: whoever confirms without a look loses nothing.
  BankSetAsideKind _kind = BankSetAsideKind.toClarify;
  String? _error;

  @override
  void dispose() {
    if (widget.note == null) _note.dispose();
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
                        [money.formatMinor(p.amountCents), ...BankMovementWords.ofPair(p)]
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
