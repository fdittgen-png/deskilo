// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a rented booking could not be moved, when the reason is the invoice its rental is on.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../money/domain/rental_invoiced_refusal_from_json.dart';
import '../domain/reservation_refusal.dart';

/// The rental and the invoice that [error] names, or null when a booking was refused for another reason or not refused.
RentalInvoicedRefusal? rentalInvoicedMoveOf(Object error) {
  if (error is! ReservationRefused) return null;
  // the typed refusal keeps only what a booking's own codes name: the invoice is read from the server's answer itself
  return switch (error.cause) {
    final cause? => switch (appFailureFrom(cause)) {
      final Refusal refusal => rentalInvoicedRefusalOf(refusal),
      _ => null,
    },
    null => null,
  };
}
