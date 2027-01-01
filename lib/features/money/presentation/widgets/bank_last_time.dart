// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "As last time": what an equal movement ended as, offered on the open movement and at the top of its ends. The button
// says the amount and the name; nothing is done before it is pressed.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_records.dart';
import '../bank_labels.dart' show bankLastTimeName;

/// The offer of [last] for [line]. A category retired since is named and not offered; an end that needs more than one
/// press leaves nothing here.
class BankLastTimeOffer extends StatelessWidget {
  const BankLastTimeOffer({required this.line, required this.last, required this.onRepeat, required this.buttonKey, super.key});

  final StoredBankLine line;
  final BankLastTime last;

  /// Does the same with [line]; null while something else is sent.
  final VoidCallback? onRepeat;

  /// The key of the button.
  final Key buttonKey;

  @override
  Widget build(BuildContext context) {
    if (!last.canRepeat && !last.isRetired) return const SizedBox.shrink();
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final (day, what) = (format.dates(DateShape.date).format(last.day), bankLastTimeName(l10n, last, moneyIn: line.isMoneyIn));
    if (last.isRetired) return Text(l10n.bankLastTimeRetired(day, what));
    final amount = format.moneyIn(line.currency).formatMinor(line.amountCents.abs());
    final said = l10n.bankLastTime(day, what);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The rate of last time is not carried over, so a cost says that it is booked without one.
        Text(last.kind == BankEntryKind.cost ? '$said · ${l10n.expenseVatNone}' : said),
        OutlinedButton(
          key: buttonKey,
          onPressed: onRepeat,
          child: Text(last.setAside == null ? l10n.bankEndsBook(amount, what) : l10n.bankLastTimeSetAside(amount, what)),
        ),
      ],
    );
  }
}
