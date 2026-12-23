// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5286 -- the payment out money in brought back, the first proposed one
// chosen, with the reason it came back. Confirming undoes the payments the
// movement out made and opens a bill it paid again, and the dialog says so.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/recorded_bank_lines.dart' show BankMovementWords;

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
                        [money.formatMinor(p.amountCents), ...BankMovementWords.ofPair(p)]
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
