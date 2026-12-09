// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the reservations calendar's rules, apart from its state. No widget, no provider, no clock: the caller
// says which day a moment falls on.

/// The days a month grid marks: a day with any of MY bookings, and a day with other members' -- a day with both
/// carries both markers (the field request behind the red and blue dots).
({Set<DateTime> mine, Set<DateTime> others}) calendarMarkerDays<T>(
  Iterable<T> bookings, {
  required String? me,
  required String Function(T booking) memberOf,
  required DateTime Function(T booking) dayOf,
}) =>
    (
      mine: {for (final b in bookings) if (memberOf(b) == me) dayOf(b)},
      others: {for (final b in bookings) if (memberOf(b) != me) dayOf(b)},
    );

/// The month [delta] months after [month] (a negative delta goes back).
DateTime monthAfter(DateTime month, int delta) => DateTime(month.year, month.month + delta);
