// SPDX-License-Identifier: AGPL-3.0-or-later

/// #4420 -- how far a date picker lets a person scroll from the date it
/// opens on. A window, not a date that is printed or chased: an hour either
/// way across a clock change moves nothing a person picks (#1231).
abstract final class PickerWindows {
  /// Back to a year ago: a date the books already hold (a payment, a count).
  static const Duration pastYear = Duration(days: 366);

  /// Two years ahead: the first occurrence of a schedule.
  static const Duration nextTwoYears = Duration(days: 730);

  /// Ten years ahead: the last occurrence of a schedule.
  static const Duration tenYears = Duration(days: 3650);

  /// Five years ahead: the due day of a planned stock count.
  static const Duration fiveYears = Duration(days: 366 * 5);
}
