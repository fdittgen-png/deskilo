// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments recorded on invoices whose answer got lost.
import '../domain/invoice_payment.dart';
import 'outstanding_attempts.dart';

/// The payments that were sent and whose answer is not known, by invoice: a form opened again by the account that sent
/// one goes on with its request.
final outstandingInvoicePaymentsProvider = outstandingAttemptsProvider<InvoicePaymentRequest>();
