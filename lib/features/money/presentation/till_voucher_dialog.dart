// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Taking meal vouchers at the till: what they are worth, at most what is left to pay, as nothing is given back on a voucher.
// Answers the amount in minor units, or null when it was cancelled.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import 'till_keypad_pad.dart';

/// Asks what the vouchers are worth, with [leftMinor] of [currency] left to pay.
Future<int?> showTillVoucherDialog(BuildContext context, {required int leftMinor, required String currency}) =>
    showAppDialog<int>(context: context, builder: (_) => _VoucherDialog(leftMinor: leftMinor, currency: currency));

class _VoucherDialog extends StatefulWidget {
  const _VoucherDialog({required this.leftMinor, required this.currency});

  final int leftMinor;
  final String currency;

  @override
  State<_VoucherDialog> createState() => _VoucherDialogState();
}

class _VoucherDialogState extends State<_VoucherDialog> {
  final _worth = TextEditingController();
  final _error = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _worth.dispose();
    _error.dispose();
    super.dispose();
  }

  void _confirm() {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final minor = format.parseMinor(_worth.text);
    if (minor == null || minor <= 0) {
      _error.value = l10n.tillVoucherInvalid;
      return;
    }
    if (minor > widget.leftMinor) {
      _error.value = l10n.tillVoucherTooMuch(format.moneyIn(widget.currency).formatMinor(widget.leftMinor));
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
          Expanded(child: Text(l10n.counterSaleTenderMealVoucher)),
          HelpDot(l10n.counterSaleTenderMealVoucher, anchor: MoneyHelpAnchor.moneyTillVoucher),
        ],
      ),
      content: ValueListenableBuilder<String?>(
        valueListenable: _error,
        builder: (context, error, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.tillLeftToPay(money.formatMinor(widget.leftMinor)), style: Theme.of(context).textTheme.titleMedium),
            const FormGap.small(),
            Text(l10n.tillVoucherNoChange),
            const FormGap(),
            AppTextField(
              key: const ValueKey('till-voucher-worth'),
              controller: _worth,
              label: l10n.tillVoucherWorth,
              error: error,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              autofocus: true,
            ),
            TillKeypadPad(target: TillKeypadTarget(_worth)),
            const FormGap.small(),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActionChip(
                key: const ValueKey('till-voucher-exact'),
                label: Text(l10n.tillCashExactAmount(money.formatMinor(widget.leftMinor))),
                onPressed: () => Navigator.of(context).pop(widget.leftMinor),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const ValueKey('till-voucher-cancel'), onPressed: () => Navigator.of(context).pop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(key: const ValueKey('till-voucher-confirm'), onPressed: _confirm, child: Text(l10n.tillVoucherTake)),
      ],
    );
  }
}
