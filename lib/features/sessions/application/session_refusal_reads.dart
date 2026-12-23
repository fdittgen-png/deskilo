// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a screen needs to know about a refusal beside its sentence: the moment a check-in opens, and whether a sale was
// refused because the business writes no invoices to customers.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/session_booking_refusal.dart';
import '../domain/session_course_refusal.dart';
import '../domain/session_refusal.dart';
import '../domain/session_roster_refusal.dart';

/// The reason the server names when the invoices to customers are switched off.
const saleInvoicesOffReason = 'invoice_feature_disabled';

/// When the check-in opens, where [error] is one that came too early and says so; else null.
DateTime? checkInOpensAt(Object error) =>
    serverErrorCode(error) == DkCode.dko14 ? SessionRosterRefusal.opensAtOf(serverErrorDetails(error)) : null;

/// Whether [error] is a sale refused because the invoices to customers are switched off.
bool saleNeedsInvoices(Object error) =>
    serverErrorCode(error) == DkCode.dki01 && serverErrorDetails(error) == saleInvoicesOffReason;

/// Why something about a course was refused, as [error] says it: the reason, and the facts beside it.
({Enum? reason, CourseRefusalFacts facts}) courseRefusalOf(Object error) {
  final details = serverErrorDetails(error);
  return (reason: SessionRefusal.of(serverErrorCode(error), details).reason, facts: CourseRefusalFacts.of(details));
}

/// The course [error] says a session is booked with; null for any other refusal, or one that does not name it.
String? courseToBookOf(Object error) {
  final (:reason, :facts) = courseRefusalOf(error);
  return reason == SessionBookingRefusal.courseOnly ? facts.courseSeriesId : null;
}
