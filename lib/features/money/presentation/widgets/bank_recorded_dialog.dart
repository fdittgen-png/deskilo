// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money in that is a customer's payment with no invoice yet: where it goes next, one choice in a dialog.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';

/// Where a customer's payment with no invoice goes next.
enum BankRecordedNext { openInvoices, match, takeBack }

/// A customer's payment with no invoice: assigned in Invoices,
/// matched here, or taken back. Null when the person leaves it.
Future<BankRecordedNext?> showBankRecordedDialog(
  BuildContext context, {
  required StoredBankLine line,
  required String name,
}) => showAppDialog<BankRecordedNext>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    return AlertDialog(
      title: Text(l10n.bankLineCustomerPayment(name)),
      content: Text(l10n.bankRecordedBody(money.formatMinor(line.amountCents), name)),
      actions: [
        TextButton(
          key: const ValueKey('bank-recorded-take-back'),
          onPressed: () => Navigator.of(context).pop(BankRecordedNext.takeBack),
          child: Text(l10n.bankRecordedTakeBack),
        ),
        TextButton(
          key: const ValueKey('bank-recorded-match'),
          onPressed: () => Navigator.of(context).pop(BankRecordedNext.match),
          child: Text(l10n.bankRecordedMatch),
        ),
        FilledButton(
          key: const ValueKey('bank-recorded-invoices'),
          onPressed: () => Navigator.of(context).pop(BankRecordedNext.openInvoices),
          child: Text(l10n.bankRecordedOpenInvoices),
        ),
      ],
    );
  },
);
