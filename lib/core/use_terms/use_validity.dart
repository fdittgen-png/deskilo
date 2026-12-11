// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718, #4799 -- how long the uses of a pass stay valid, as the one catalogue keeps it (1116's `validity_rule`): a number
// of days, a number of months, to the end of the calendar month, or without end. One definition, read by the catalogue
// (use_catalogue.dart) and the studio's products (session_products.dart) alike.

/// How long the uses of a pass stay valid.
enum Validity {
  days,
  months,
  calendarMonth,
  none;

  /// The `validity_rule` column's value as this enum; days for a value this app does not know, as the column's default.
  static Validity of(String? wire) => switch (wire) {
    'months' => Validity.months,
    'calendar_month' => Validity.calendarMonth,
    'none' => Validity.none,
    _ => Validity.days,
  };
}
