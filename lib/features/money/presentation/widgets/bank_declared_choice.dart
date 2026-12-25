// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments customers declared that a movement in may be, before any invoice.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_records.dart';

/// The day the customer said they paid [p], and how many invoices that settled.
String bankDeclaredDetail(BuildContext context, DeclaredPayment p) {
  final day = appFormatOf(context).dates(DateShape.date);
  return context.l10n.bankMatchDeclaredLine(p.paidOn == null ? '' : day.format(p.paidOn!), p.invoiceNumbers.length);
}

/// The declared payments of [line] to choose from.
class BankDeclaredChoice extends StatelessWidget {
  const BankDeclaredChoice({required this.line, required this.onChosen, super.key});

  final StoredBankLine line;

  /// Told the payment the movement is.
  final ValueChanged<DeclaredPayment> onChosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        context.l10n.bankMatchDeclaredHeading,
        key: const ValueKey('bank-match-declared-heading'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      for (final p in line.declaredCandidates)
        ListTile(
          key: ValueKey('bank-match-declared-${p.id}'),
          title: Text('${p.payer} · ${appFormatOf(context).moneyIn(line.currency).formatMinor(p.amountCents)}'),
          subtitle: Text(bankDeclaredDetail(context, p)),
          onTap: () => onChosen(p),
        ),
    ],
  );
}
