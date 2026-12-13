// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4892 — what an invoice still owes, as the printed documents state it: the
// invoice, its reminders and the statement of the month it covers read the one
// [InvoiceBalance] the screens read, never the total alone.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/i18n/money_format.dart';
import 'invoice_balance.dart';

/// The balance placeholders of a document about an invoice whose [balance]
/// is known, in the document's conventions ([strings]) and [currencyCode]:
/// `paid_so_far`, `credited` and `remaining_to_pay`, once a payment or a
/// credit changed what is owed ([InvoiceBalance.moved]). Each is '' otherwise
/// (and the documents print the total as the balance due); `paid_so_far` and
/// `credited` are '' when nothing was paid, or credited.
Map<String, Object?> invoiceBalanceData(
  ReportStrings strings,
  String? currencyCode,
  InvoiceBalance? balance,
) {
  final moved = balance != null && balance.moved;
  final currency = documentMoneyFormat(currencyCode, locale: strings.formatLocale);
  String amount(int cents) => moved && cents != 0 ? currency.formatMinor(cents) : '';
  return {
    'paid_so_far': amount(balance?.paidCents ?? 0),
    'credited': amount(-(balance?.creditedCents ?? 0)),
    // #4959 -- a remainder this app cannot know is said, never printed as an amount.
    'remaining_to_pay': !moved ? '' : balance.remainingUnknown ? strings.awaitingVerification : currency.formatMinor(balance.remainingCents),
  };
}
