// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the paper of a credit note says apart from an invoice: which invoice it
// corrects, and nothing about paying it, since the business owes the amount.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

/// The entries of [invoice]'s paper that differ when it is a credit note, empty for any other document: the number and
/// the day of the [credited] invoice, and no day, terms or clauses of a payment. Without [credited] the number the
/// credit note keeps itself stands alone.
Map<String, Object?> creditNotePaperData(Invoice invoice, {required Invoice? credited, required String? dateLocale}) => {
  if (invoice.isCreditNote) ...{
    'corrected_number': credited?.number ?? invoice.replacesNumber,
    'corrected_issued': credited == null ? '' : DateFormat.yMMMd(dateLocale).format(credited.issuedAt),
    for (final key in const ['due_date', 'payment_terms', 'escompte', 'late_penalty', 'recovery_indemnity']) key: '',
  },
};
