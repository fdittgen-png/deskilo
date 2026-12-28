// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields only some documents have. A document that has none of them keeps its data exactly as it was, so what it
// prints does not change; in a template such a field reads there as no, or as empty.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'document_handover.dart' show DocumentHandover;
import 'standalone_invoice.dart' show StandaloneLine;

/// The field `deposit_invoice` or `final_invoice`, on an invoice that asks for a deposit or takes one off.
Map<String, Object?> depositMarkData(Invoice invoice) => invoice.isDepositInvoice
    ? const {'deposit_invoice': true}
    : invoice.isFinalInvoice ? const {'final_invoice': true} : const {};

/// The field `delivery_term` of an [invoice] that keeps one: the code and the place as they were entered.
Map<String, Object?> invoiceDeliveryTermData(Invoice invoice) => _deliveryTerm(invoice.deliveryTerm);

/// The field `delivery_term` of a quote or an order whose [handover] names one, while there are goods among its [lines].
Map<String, Object?> deliveryTermData(DocumentHandover handover, Iterable<StandaloneLine> lines) =>
    _deliveryTerm(lines.any((line) => line.suppliesGoods) ? handover.term?.text ?? '' : '');

/// The field with the term [text], or nothing for a document that names none.
Map<String, Object?> _deliveryTerm(String text) => text.isEmpty ? const {} : {'delivery_term': text};
