// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5220 -- one payment instruction per invoice. Without terms of its own (the owner's text, the customer's or a
// payment-term profile), an invoice printed the default wording, "Payment on receipt.", while the date it fell due
// was frozen at issue a reminder delay later: two deadlines on one page. The default wording now states the delay
// the invoice was issued with; terms of its own are printed as written.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/time/calendar_days.dart';

/// The payment terms [terms] an invoice issued on [issuedAt] and due on [dueAt] prints: its own text as written; the
/// default wording, when the invoice is due later than its issue, as that delay in calendar days.
String coherentPaymentTerms(
  ReportStrings strings,
  QualifiedClause terms, {
  DateTime? issuedAt,
  DateTime? dueAt,
}) {
  if (terms.basis != ClauseBasis.statutoryDefault || issuedAt == null || dueAt == null) return terms.text;
  final days = calendarDaysBetween(issuedAt, dueAt);
  return days <= 0 ? terms.text : strings.termsDue(days, false);
}
