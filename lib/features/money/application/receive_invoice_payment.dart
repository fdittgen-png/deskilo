// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sends a payment of an invoice and says what came of it.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/invoice_commands.dart';

/// Sends [payment] once: taken, refused in the server's words, or not reached. Not reached is not refused: it may have
/// been booked, and the same request may be sent again, which the server answers without booking twice.
Future<CommandOutcome<InvoicePaymentTaken>> sendInvoicePayment(InvoiceCommands commands, InvoicePaymentRequest payment) =>
    runCommand(() => commands.takeInvoicePayment(payment), what: 'invoice payment');
