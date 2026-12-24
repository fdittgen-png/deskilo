// SPDX-License-Identifier: AGPL-3.0-or-later

/// How a command on a reservation that exists can end, wherever it was given:
/// on the reservation's own sheet or in the calendar. The names are written
/// into kept recordings and guides and never change.
abstract final class ReservationOutcomes {
  static const checkedIn = 'reservation.checked_in';
  static const checkedOut = 'reservation.checked_out';
  static const cancelled = 'reservation.cancelled';
  static const refused = 'reservation.refused';
  static const unknown = 'reservation.unknown';
}
