// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place rented out every week or every month until a day: the dates it falls on by the business's clock, and what is wrong
// with a repeat that cannot be booked. The server walks the same dates (space_rental_series_windows); the form checks its
// fields with this and the Demo books by it.
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show vatSplit;
import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/calendar_days.dart';
import '../../../core/time/wall_instant.dart';
import 'price_units.dart';
import 'space_rental.dart';

/// The most dates one series books; the server's bound is space_rental_series_max_dates.
const maxRentalSeriesDates = 60;

/// How often a rental repeats. A member's own series has other steps and no month, so the two are not one list.
enum RentalRepeat { weekly, monthly }

/// A repeat asked for: the place and the time of its first date as [SpaceRentalAsk] has them, how often it repeats, and the
/// last day a date may fall on.
typedef RentalSeriesAsk = ({
  String workspaceId,
  RentalPlace place,
  DateTime startsAt,
  DateTime? endsAt,
  PriceUnit? unit,
  int? units,
  RentalRepeat repeat,
  DateTime until,
});

/// One date of a repeat: its calendar day in the business, and from when until when the place is rented.
typedef RentalWindow = ({DateTime day, DateTime startsAt, DateTime endsAt});

/// Why a repeat cannot be booked as it stands.
enum RentalSeriesProblem { untilBeforeStart, tooMany, overlap, noTime }

/// The dates of a repeat, or its problem and the day it is about where it has one.
typedef RentalWindows = ({List<RentalWindow> windows, RentalSeriesProblem? problem, DateTime? day});

/// The dates of [ask] on the clock of [location], its lengths counted by [rules]. Each is counted from the first, so a month
/// without that day has its last day and the next month has the day again.
RentalWindows rentalSeriesWindows(RentalSeriesAsk ask, tz.Location location, PriceUnitRules rules) {
  RentalWindows wrong(RentalSeriesProblem problem, [DateTime? day]) => (windows: const [], problem: problem, day: day);
  DateTime? endOf(DateTime start) => switch ((ask.unit, ask.units)) {
    (final unit?, final n?) => priceUnitSpanEnd(unit.wire, start, n, location, rules),
    _ => null,
  };
  final first = tz.TZDateTime.from(ask.startsAt, location);
  final firstDay = DateTime.utc(first.year, first.month, first.day);
  final last = DateTime.utc(ask.until.year, ask.until.month, ask.until.day);
  if (last.isBefore(firstDay)) return wrong(RentalSeriesProblem.untilBeforeStart);
  final firstEnd = endOf(ask.startsAt) ?? ask.endsAt;
  if (firstEnd == null) return wrong(RentalSeriesProblem.noTime, _plain(firstDay));
  final end = tz.TZDateTime.from(firstEnd, location);
  final nights = DateTime.utc(end.year, end.month, end.day).difference(firstDay).inDays;

  final windows = <RentalWindow>[];
  for (var k = 0; ; k++) {
    final day = _dayAt(firstDay, ask.repeat, k);
    if (day.isAfter(last)) return (windows: windows, problem: null, day: null);
    if (k >= maxRentalSeriesDates) return wrong(RentalSeriesProblem.tooMany);
    final startsAt = k == 0 ? ask.startsAt : _instant(location, day, first);
    final endsAt = k == 0
        ? firstEnd
        : ask.unit == null || ask.units == null
        ? _instant(location, addCalendarDays(day, nights), end)
        : endOf(startsAt);
    if (endsAt == null || !endsAt.isAfter(startsAt)) return wrong(RentalSeriesProblem.noTime, _plain(day));
    // a rental longer than the step would take its own next date
    if (windows.lastOrNull?.endsAt.isAfter(startsAt) ?? false) return wrong(RentalSeriesProblem.overlap, _plain(day));
    windows.add((day: _plain(day), startsAt: startsAt, endsAt: endsAt));
  }
}

/// The day of the date number [k] of a repeat that begins on [first].
DateTime _dayAt(DateTime first, RentalRepeat repeat, int k) => switch (repeat) {
  RentalRepeat.weekly => DateTime.utc(first.year, first.month, first.day + DateTime.daysPerWeek * k),
  RentalRepeat.monthly => DateTime.utc(
    first.year,
    first.month + k,
    min(first.day, DateTime.utc(first.year, first.month + k + 1, 0).day),
  ),
};

/// [day] as a date-only value, as the forms and the formats take one.
DateTime _plain(DateTime day) => DateTime(day.year, day.month, day.day);

/// The instant the clock shows the time of [wall] on [day]. A skipped time is read an hour on, one that happens twice as its
/// first occurrence, as the server reads the later dates of a series.
DateTime _instant(tz.Location location, DateTime day, DateTime wall) =>
    switch (resolveWallTime(location, day.year, day.month, day.day, wall.hour, wall.minute)) {
      WallExact(:final instant) => instant,
      WallGap(:final forward) => forward,
      WallFold(:final first) => first,
    }.toUtc();

/// The day of a series a refusal is about, from the refusal's details; null when it names none.
DateTime? rentalSeriesRefusedDay(String? details) {
  final named = RegExp(r'"series_date"\s*:\s*"(\d{4}-\d{2}-\d{2})"').firstMatch(details ?? '');
  return named == null ? null : DateTime.parse(named.group(1)!);
}

/// One date of a repeat before it is booked: its day, whether the place is taken then, and what a free one costs with the
/// VAT inside it, in percent; null where no price holds this length.
typedef RentalSeriesDate = ({DateTime day, bool taken, int? amountMinor, double vatPercent});

/// The dates of a repeat as the form lists them before the tap.
@immutable
class RentalSeriesDates {
  const RentalSeriesDates(this.dates);

  final List<RentalSeriesDate> dates;

  /// The days the place is taken: they are left out.
  List<DateTime> get taken => [
    for (final d in dates)
      if (d.taken) d.day,
  ];

  /// The free days no price holds: the server refuses the repeat while there is one.
  List<DateTime> get unpriced => [
    for (final d in dates)
      if (!d.taken && d.amountMinor == null) d.day,
  ];

  Iterable<RentalSeriesDate> get _charged => dates.where((d) => !d.taken && d.amountMinor != null);

  /// How many dates are booked.
  int get free => dates.where((d) => !d.taken).length;

  /// What the free dates cost together, VAT inside.
  int get amountMinor => _charged.fold(0, (sum, d) => sum + d.amountMinor!);

  /// That amount without its VAT, split date by date as each is charged.
  int get netMinor => _charged.fold(0, (sum, d) => sum + vatSplit(d.amountMinor!, d.vatPercent).netCents);

  /// The VAT rates inside the amount: one, or more when the rate changes between two dates.
  Set<double> get vatPercents => {for (final d in _charged) d.vatPercent};
}

/// One booking of a repeat: its reservation and when it starts.
typedef RentalSeriesDateBooked = ({String reservationId, DateTime startsAt});

/// A repeat booked: how many dates, each date's booking, the days left out because the place was taken, and what is charged
/// in all.
typedef RentalSeriesBooked = ({
  int booked,
  List<RentalSeriesDateBooked> reservations,
  List<DateTime> taken,
  int amountCents,
});

/// The reservations of [dates] that an invoice made right away bills: those in the calendar month of the first date, where
/// [location] is the business's. The later months wait until their day has come.
List<String> reservationsOfFirstMonth(List<RentalSeriesDateBooked> dates, tz.Location location) {
  final inOrder = [...dates]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  (int, int) monthOf(RentalSeriesDateBooked d) {
    final local = tz.TZDateTime.from(d.startsAt, location);
    return (local.year, local.month);
  }

  return [
    for (final d in inOrder)
      if (monthOf(d) == monthOf(inOrder.first)) d.reservationId,
  ];
}
