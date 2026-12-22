// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter/widgets.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/booking_window_label.dart';
import '../../domain/reservation_repository.dart' show SeriesPattern;

/// One booking range as humans read it (field report: a full-day booking
/// showed as "00:00 – 00:00"): canonical day windows get their names —
/// "Full day", "Morning · 00:00 – 13:00", "Afternoon · 13:00 – 24:00" —
/// and free ranges read from–to on the window's own wall clock, with a
/// next-midnight end written 24:00, never 00:00. A window over more than one day
/// prints both its dates, and whole days print their dates only.
String bookingRangeText(
  // #1277 — nullable so this stays a PURE function: its unit test builds
  // an AppFormat and never pumps a widget. Null means the product's own
  // words, which is what a workspace that renamed nothing renders.
  BuildContext? context,
  AppFormat format,
  AppLocalizations l10n,
  DateTime start,
  DateTime end,
) {
  final timeFormat = format; // #1150 — the member's clock and zone
  String fmt(DateTime t) => timeFormat.time(t);
  String fmtEnd() {
    final display = format.wall(end);
    final isNextMidnight = display.hour == 0 &&
        display.minute == 0 &&
        end.isAfter(start);
    return isNextMidnight ? '24:00' : timeFormat.time(end);
  }

  return switch (bookingWindowKindOf(start, end)) {
    BookingWindowKind.fullDay => lexiconText(context, key: 'reserveFullDayChip', fallback: l10n.reserveFullDayChip),
    BookingWindowKind.morning =>
      l10n.dotPair(
        lexiconText(context, key: 'planMorningChip', fallback: l10n.planMorningChip),
        '${fmt(start)} – ${fmtEnd()}',
      ),
    BookingWindowKind.afternoon =>
      l10n.dotPair(
        lexiconText(context, key: 'planAfternoonChip', fallback: l10n.planAfternoonChip),
        '${fmt(start)} – ${fmtEnd()}',
      ),
    BookingWindowKind.times when _spansDays(format, start, end) => _daysText(format, start, end),
    BookingWindowKind.times => '${fmt(start)} – ${fmtEnd()}',
  };
}

/// [bookingRangeText] with its [day] in front, for a place that names the day of a booking beside its time. A window over
/// more than one day stands alone: it prints its own dates, and its first day twice would read as another one.
String bookingDayAndRangeText(
  BuildContext? context,
  AppFormat format,
  AppLocalizations l10n, {
  required String day,
  required DateTime start,
  required DateTime end,
}) {
  final range = bookingRangeText(context, format, l10n, start, end);
  final datesInRange = bookingWindowKindOf(start, end) == BookingWindowKind.times && _spansDays(format, start, end);
  return datesInRange ? range : '$day · $range';
}

/// [instant] on the clock [AppFormat.date] and [AppFormat.time] write it in. They convert a zone-carrying value too, which
/// [AppFormat.wall] passes through, so the days compared here are always the days printed.
DateTime _printed(AppFormat format, DateTime instant) =>
    format.wall(DateTime.fromMicrosecondsSinceEpoch(instant.microsecondsSinceEpoch, isUtc: true));

/// The last moment inside a window that ends at [end]: an end at midnight belongs to the day before it.
DateTime _lastMoment(DateTime end) => end.subtract(const Duration(microseconds: 1));

/// Whether the window from [start] to [end] touches more than one day.
bool _spansDays(AppFormat format, DateTime start, DateTime end) =>
    end.isAfter(start) &&
    !DateUtils.isSameDay(_printed(format, start), _printed(format, _lastMoment(end)));

/// A window over several days: "22 Dec 2026, 12:31 – 22 Jan 2027, 12:31", or for whole days "22 Dec 2026 – 24 Dec 2026",
/// the last day included.
String _daysText(AppFormat format, DateTime start, DateTime end) {
  bool atMidnight(DateTime t) => _printed(format, t) == DateUtils.dateOnly(_printed(format, t));
  final lastDay = format.date(_lastMoment(end));
  if (atMidnight(start) && atMidnight(end)) return '${format.date(start)} – $lastDay';
  final until = atMidnight(end) ? '24:00' : format.time(end);
  return '${format.date(start)}, ${format.time(start)} – $lastDay, $until';
}

/// The repetition modality of a series booking: the stored pattern's
/// label (0034), or the generic recurring label for pre-0034 series.
String repeatLabelText(AppLocalizations l10n, String? seriesPattern) {
  return switch (SeriesPattern.values.asNameMap()[seriesPattern]) {
    SeriesPattern.daily => l10n.repeatDaily,
    SeriesPattern.weekdays => l10n.repeatWeekdays,
    SeriesPattern.weekly => l10n.repeatWeekly,
    null => l10n.reservationRecurring,
  };
}
