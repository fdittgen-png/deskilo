// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What happened to the invoices of one customer, each with its day: the payments and the reminders, one by one.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/foundation.dart';

/// The dated payments and reminders of the invoices of one customer.
@immutable
class InvoiceSteps {
  const InvoiceSteps({this.payments = const {}, this.reminders = const {}});

  /// By invoice, every payment that counts on it, the first day first. One that waits for an approval is left out.
  final Map<String, List<TaxPointPayment>> payments;

  /// By invoice, the instant of every reminder sent for it, the first one first.
  final Map<String, List<DateTime>> reminders;
}
