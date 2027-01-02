// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a payment on an invoice: the payment of the invoice, or a part payment with what is left to pay.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_event.dart';

/// The line of the payment [event]; [amount] is what was paid, formatted in [currency].
///
/// The event keeps what was due when the payment came. Where it does not say so, or a credit note was paid back, no
/// rest is named: what is not known is not announced.
String invoicePaymentLine(AppLocalizations l10n, WorkspaceEvent event, String amount, MoneyFormat currency) {
  final number = event.payload['number'] as String? ?? '';
  final due = (event.payload['due_cents'] as num?)?.toInt();
  final paid = (event.payload['paid_cents'] as num?)?.toInt();
  final left = due == null || paid == null ? 0 : due - paid;
  if (left <= 0 || event.payload['resolution'] == MatchResolution.refunded.wire) {
    return l10n.eventInvoicePaid(number, amount);
  }
  return l10n.eventInvoicePartPaid(amount, number, currency.formatMinor(left));
}
