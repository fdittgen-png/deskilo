// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5220 -- one payment instruction per invoice. Without terms of its own (the owner's text, the customer's or a
// payment-term profile), an invoice printed the default wording, "Payment on receipt.", while the date it fell due
// was frozen at issue a reminder delay later: two deadlines on one page. The default wording now states the delay
// the invoice was issued with; terms of its own are printed as written.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:meta/meta.dart';

import '../../../core/time/calendar_days.dart';
import 'report_placeholder.dart';

/// The payment terms [terms] an invoice issued on [issuedAt] and due on [dueAt] prints: its own text as written; the
/// default wording, when the invoice is due later than its issue, as that delay in calendar days.
@visibleForTesting
String coherentPaymentTerms(
  ReportStrings strings,
  String terms, {
  DateTime? issuedAt,
  DateTime? dueAt,
}) {
  if (terms != strings.paymentTermsDefault || issuedAt == null || dueAt == null) return terms;
  final days = calendarDaysBetween(issuedAt, dueAt);
  return days <= 0 ? terms : strings.termsDue(days, false);
}

/// The payment terms [terms] followed by the sentence [method] that says how the document will be paid, in one paragraph;
/// either may be empty. An order and its invoice print the same.
String termsWithMethod(String? terms, String? method) =>
    [?terms?.trim(), ?method?.trim()].where((part) => part.isNotEmpty).join(' ');

/// [legal] (the legal mention data of [invoice]) with its `payment_terms` stated coherently with [dueAt], followed by
/// how the invoice will be paid where it names a method. Without one the terms are printed as they stand.
Map<String, Object?> withDueTerms(
  ReportStrings strings,
  Map<String, Object?> legal,
  Invoice invoice,
  DateTime? dueAt,
) {
  final key = ReportPlaceholder.paymentTerms.key;
  final terms = coherentPaymentTerms(strings, '${legal[key] ?? ''}', issuedAt: invoice.issuedAt, dueAt: dueAt);
  return {
    ...legal,
    key: switch (invoice.paymentMethod) {
      '' => terms,
      final method => termsWithMethod(terms, strings.paymentMethodLine(method)),
    },
  };
}
