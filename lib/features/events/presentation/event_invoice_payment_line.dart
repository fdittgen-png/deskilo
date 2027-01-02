// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a payment on an invoice: the payment of the invoice, or a part payment with what is left to pay.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/invoice_payment_from_json.dart';
import '../domain/workspace_event.dart';

/// The line of the payment [event]; [amount] is what was paid, formatted in [currency].
///
/// The event keeps what was due when the payment came. Where it does not say so, or a credit note was paid back, no
/// rest is named: what is not known is not announced.
String invoicePaymentLine(AppLocalizations l10n, WorkspaceEvent event, String amount, MoneyFormat currency) {
  final payment = invoicePaymentFromJson(event, refunded: MatchResolution.refunded.wire);
  return payment.paidBack || payment.leftCents == 0
      ? l10n.eventInvoicePaid(payment.number, amount)
      : l10n.eventInvoicePartPaid(amount, payment.number, currency.formatMinor(payment.leftCents));
}
