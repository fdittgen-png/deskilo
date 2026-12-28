// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- taking cash: the amount the customer gave, "exact" for the total, the change said by the till. Answers the
// amount in minor units, or null when it was cancelled.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, cashNotesOf;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../domain/till_quantity.dart';
import 'till_keypad_pad.dart';

/// Asks the cash given for [totalMinor] of [currency]; a typed amount that is not a number is said under its field.
Future<int?> showTillCashDialog(BuildContext context, {required int totalMinor, required String currency}) =>
    showAppDialog<int>(context: context, builder: (_) => _CashDialog(totalMinor: totalMinor, currency: currency));

class _CashDialog extends StatefulWidget {
  const _CashDialog({required this.totalMinor, required this.currency});

  final int totalMinor;
  final String currency;

  @override
  State<_CashDialog> createState() => _CashDialogState();
}

class _CashDialogState extends State<_CashDialog> {
  final _given = TextEditingController();
  final _error = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _given.dispose();
    _error.dispose();
    super.dispose();
  }

  void _confirm() {
    final minor = appFormatOf(context).parseMinor(_given.text);
    if (minor == null || minor <= 0) {
      _error.value = context.l10n.tillCashInvalid;
      return;
    }
    // #4874 -- less cash than the total is said here, and the dialog stays open for the right amount
    if (minor < widget.totalMinor) {
      _error.value = context.l10n.tillCashShort;
      return;
    }
    Navigator.of(context).pop(minor);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.currency);
    return AlertDialog(
      // over an open keyboard a phone has no room for all of it at once
      scrollable: true,
      title: Row(
        children: [
          Expanded(child: Text(l10n.tillPayCash)),
          HelpDot(l10n.tillPayCash, anchor: MoneyHelpAnchor.moneyTillPay),
        ],
      ),
      content: ValueListenableBuilder<String?>(
        valueListenable: _error,
        builder: (context, error, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.tillTotalDue(money.formatMinor(widget.totalMinor)), style: Theme.of(context).textTheme.titleMedium),
            const FormGap(),
            AppTextField(
              key: const ValueKey('till-cash-given'),
              controller: _given,
              label: l10n.tillCashGiven,
              error: error,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              autofocus: true,
            ),
            TillKeypadPad(target: TillKeypadTarget(_given)),
            const FormGap.small(),
            // #4820 -- the quick amounts are named as such, the exact one first and with its sum
            Text(l10n.tillCashQuick, style: Theme.of(context).textTheme.labelMedium),
            const FormGap.small(),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                ActionChip(
                  key: const ValueKey('till-cash-exact'),
                  label: Text(l10n.tillCashExactAmount(money.formatMinor(widget.totalMinor))),
                  onPressed: () => Navigator.of(context).pop(widget.totalMinor),
                ),
                // the notes a customer may hand over, worked out from the currency's own decimals
                for (final amount in tillCashSuggestions(widget.totalMinor, minorDigits: Currencies.minorDigits(widget.currency), notes: cashNotesOf(widget.currency)))
                  if (amount != widget.totalMinor)
                    ActionChip(
                      key: ValueKey('till-cash-note-$amount'),
                      label: Text(money.formatMinor(amount)),
                      onPressed: () => Navigator.of(context).pop(amount),
                    ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const ValueKey('till-cash-cancel'), onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(key: const ValueKey('till-cash-confirm'), onPressed: _confirm, child: Text(l10n.tillPayCash)),
      ],
    );
  }
}
