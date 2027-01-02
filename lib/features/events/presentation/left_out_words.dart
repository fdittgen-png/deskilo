// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentences about an invoice that a payment did not reach: said to who approves the payment, under What needs you and
// on the page of the invoice.
import '../../../l10n/app_localizations.dart';
import '../domain/left_out_invoice.dart';

/// Which invoice the payment did not reach, and why.
String leftOutText(AppLocalizations l10n, LeftOutReason reason, String number) => l10n.paymentLeftOpen(reason.name, number);

/// What to add once a payment was approved: a line for each invoice of [left], or that it could not be read when [left]
/// is null. Null when the payment reached every invoice it named.
String? leftOutAfterApproval(AppLocalizations l10n, List<LeftOutInvoice>? left) => switch (left) {
  null => l10n.paymentLeftOpenUnread,
  [] => null,
  _ => [for (final i in left) leftOutText(l10n, i.reason, i.number)].join('\n'),
};
