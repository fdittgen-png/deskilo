// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/time/calendar_days.dart';

/// The days the next period of the books can take, from what is closed already and the day of the business.
class BookPeriodDays {
  const BookPeriodDays._({required this.proposed, required this.last, required this._closed});

  /// The days on [businessDay] of a business whose books hold [periods]; one that was reopened counts no more.
  factory BookPeriodDays.of(Iterable<BookPeriod> periods, DateTime businessDay) {
    final closed = [for (final p in periods) if (p.closed) p]..sort((a, b) => a.from.compareTo(b.from));
    final last = addCalendarDays(businessDay, -1);
    if (closed.isEmpty) {
      return BookPeriodDays._(proposed: DateTime(businessDay.year, businessDay.month - 1), last: last, closed: closed);
    }
    final begins = periods.map((p) => p.from).reduce((a, b) => b.isBefore(a) ? b : a);
    var next = begins;
    DateTime? gap;
    for (final p in closed) {
      if (gap == null && p.from.isAfter(next)) gap = next;
      if (!p.to.isBefore(next)) next = addCalendarDays(p.to, 1);
    }
    return BookPeriodDays._(proposed: next.isAfter(last) ? gap ?? next : next, last: last, closed: closed);
  }

  /// The periods that are closed, by their first day.
  final List<BookPeriod> _closed;

  /// The day the next period starts on: the one after the last closed day; without one, the first of the month before.
  /// Where everything up to yesterday is closed but for days in between, as after a reopening, the first of those.
  final DateTime proposed;

  /// The last day a period can end on: yesterday.
  final DateTime last;

  /// Whether every day that is over is closed already, so there is nothing to choose.
  bool get nothingToClose => proposed.isAfter(last);

  /// The first day on which something can be closed again: the one after [proposed].
  DateTime get closableFrom => addCalendarDays(proposed, 1);

  /// The day proposed as the last one of a period that starts on [first]: the end of its month, [last] where that month
  /// still runs, or the day before the next closed period where that comes earlier.
  DateTime lastDayFor(DateTime first) {
    var end = DateTime(first.year, first.month + 1, 0);
    if (end.isAfter(last)) end = last;
    for (final p in _closed) {
      if (p.from.isAfter(first) && !p.from.isAfter(end)) return addCalendarDays(p.from, -1);
    }
    return end;
  }
}
