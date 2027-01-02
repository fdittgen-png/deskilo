// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is still open for the person at one business before they end something there: their booked places and the
// invoices still to be paid. A number that could not be read is null, which is "not known" and never "none".

/// How many things were counted; [more] when the business holds more of them than the first answer brought.
typedef CountedThings = ({int count, bool more});

/// The open things of one business.
class OpenAtBusiness {
  const OpenAtBusiness({this.places, this.until, this.invoices});

  /// Nothing of it could be read.
  static const OpenAtBusiness unknown = OpenAtBusiness();

  /// The booked places and sessions still to come, up to the day [until]; null when that is not known.
  final CountedThings? places;

  /// The day of the last booking found; where there is none, the last day the bookings were asked for.
  final DateTime? until;

  /// The invoices still owed; null when that is not known.
  final int? invoices;
}
