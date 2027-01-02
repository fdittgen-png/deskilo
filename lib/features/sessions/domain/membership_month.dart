// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar months a membership with a price is sold and invoiced by: what the first price covers and when the next month
// is asked. A day here is a day of the business, without a time.

/// The last day of the month of [day].
DateTime monthEndOf(DateTime day) => DateTime(day.year, day.month + 1, 0);

/// The first day of the month after that of [day].
DateTime nextMonthStartOf(DateTime day) => DateTime(day.year, day.month + 1);

/// The days the first price of a membership covers, and the day from which the price is asked again every month.
typedef FirstMonth = ({DateTime from, DateTime to, DateTime next});

/// The first month of a membership that starts on [start]: to the end of that calendar month, however late in it.
FirstMonth firstMonthFrom(DateTime start) =>
    (from: DateTime(start.year, start.month, start.day), to: monthEndOf(start), next: nextMonthStartOf(start));
