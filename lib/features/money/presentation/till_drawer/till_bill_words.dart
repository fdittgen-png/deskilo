// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a bill paid from the drawer: recorded as paid, or why not and
// who can do it. The drawer says them right after a paid-out, the list of the
// bills that wait beside each one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/till_bill.dart';
import '../../domain/till_drawer.dart' show DrawerEntryMade;

/// Why the payment of a bill is not recorded, and who can do something about it.
String tillBillBlockText(AppLocalizations l10n, TillBillBlock block) => switch (block) {
  TillBillBlock.notAllowed => l10n.tillBillNotAllowed,
  TillBillBlock.notApproved => l10n.tillBillNotApproved,
  TillBillBlock.held => l10n.tillBillHeld,
  TillBillBlock.notOpen => l10n.tillBillNotOpen,
  TillBillBlock.currency => l10n.tillBillCurrency,
  TillBillBlock.paid => l10n.tillBillPaid,
  TillBillBlock.otherPerson => l10n.tillBillOtherPerson,
  TillBillBlock.periodClosed => l10n.tillBillPeriodClosed,
  TillBillBlock.refused => l10n.tillBillRefused,
};

/// What was recorded for a bill in [currency], and what of the money is left over when the bill owed less.
String tillBillSettledText(AppLocalizations l10n, AppFormat format, TillBillAnswer answer, String currency) {
  final amount = format.moneyIn(currency).formatMinor;
  return answer.leftCents > 0
      ? l10n.tillBillRecordedRest(amount(answer.amountCents), amount(answer.leftCents))
      : l10n.tillBillRecorded(amount(answer.amountCents));
}

/// Says what a cash entry in [currency] came to: recorded, with the bill it paid, or that its bill still waits and why.
/// [offered]: the person may open the bills that wait.
void sayDrawerEntry(BuildContext context, DrawerEntryMade made, {required String currency, required bool offered}) {
  final l10n = context.l10n;
  final bill = made.bill;
  final block = bill?.block;
  if (bill == null || block == null) {
    return AppSnack.success(
      context,
      bill == null ? l10n.tillDrawerEntryDone : tillBillSettledText(l10n, appFormatOf(context), bill, currency),
    );
  }
  // a reason to act on is read at leisure, not in a line that goes away
  unawaited(
    showAppDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.tillDrawerBillWaitsTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.tillDrawerBillWaits),
              Text(tillBillBlockText(l10n, block), key: ValueKey('drawer-bill-${block.wire}')),
            ],
          ),
        ),
        actions: [
          if (offered)
            TextButton(
              key: const ValueKey('drawer-bill-open'),
              onPressed: () {
                Navigator.of(dialog).pop();
                unawaited(context.push(Routes.tillBills));
              },
              child: Text(l10n.tillBillsTitle),
            ),
          FilledButton(
            key: const ValueKey('drawer-bill-close'),
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(l10n.commonOk),
          ),
        ],
      ),
    ),
  );
}
