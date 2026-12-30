// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/time/calendar_days.dart';

/// Whether a period whose last day is [to] is over on [businessDay], the day of the business: on the last day itself a
/// payment can still come in.
bool bookPeriodIsOver(DateTime to, DateTime businessDay) => calendarDaysBetween(to, businessDay) > 0;

/// The days the next period of the books can take, from what is closed already and the day of the business.
class BookPeriodDays {
  const BookPeriodDays._({required this.proposed, required this.last});

  /// The days on [businessDay] of a business whose books hold [periods]; one that was reopened counts no more.
  factory BookPeriodDays.of(Iterable<BookPeriod> periods, DateTime businessDay) {
    DateTime? closedTo;
    for (final p in periods) {
      if (p.closed && (closedTo == null || p.to.isAfter(closedTo))) closedTo = p.to;
    }
    return BookPeriodDays._(
      proposed: closedTo == null
          ? DateTime(businessDay.year, businessDay.month - 1)
          : addCalendarDays(closedTo, 1),
      last: addCalendarDays(businessDay, -1),
    );
  }

  /// The day the next period starts on: the one after the last closed day; without one, the first of the month before.
  final DateTime proposed;

  /// The last day a period can end on: yesterday.
  final DateTime last;

  /// Whether every day that is over is closed already, so there is nothing to choose.
  bool get nothingToClose => proposed.isAfter(last);

  /// The first day on which something can be closed again: the one after [proposed].
  DateTime get closableFrom => addCalendarDays(proposed, 1);

  /// The day proposed as the last one of a period that starts on [first]: the end of its month, or [last] where that month
  /// still runs.
  DateTime lastDayFor(DateTime first) {
    final monthEnd = DateTime(first.year, first.month + 1, 0);
    return monthEnd.isAfter(last) ? last : monthEnd;
  }
}
