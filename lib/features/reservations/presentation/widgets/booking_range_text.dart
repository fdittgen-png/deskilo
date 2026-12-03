// SPDX-License-Identifier: AGPL-3.0-or-later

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
/// next-midnight end written 24:00, never 00:00.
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
    BookingWindowKind.times => '${fmt(start)} – ${fmtEnd()}',
  };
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
