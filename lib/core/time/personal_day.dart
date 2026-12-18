// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 -- the person's own day. The person's calendar holds the dates of several businesses, each in its own zone;
// it is read on the person's own clock, the zone of the device they hold, never on one business's (a business's date
// is businessDateOf, business_day.dart).

/// The calendar date of [instant] on the person's own clock, date-only.
DateTime personalDateOf(DateTime instant) {
  final local = instant.toLocal();
  return DateTime(local.year, local.month, local.day);
}
