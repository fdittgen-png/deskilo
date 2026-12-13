// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar hub's step bar label, apart from the hub's state.
import '../../../../../core/i18n/app_format.dart';
import '../../../../../core/ui/calendar/calendar_view.dart';
import '../../../../../l10n/app_localizations.dart';

/// The step bar's label of what is on screen: "Next 30 days · 2 Sep", "1 – 7 Sep", "September 2026". [at] is the
/// instant of a day's hour on the business's clock.
String calendarStepLabel(
  AppLocalizations l10n,
  AppFormat format,
  CalendarSelection s, {
  required DateTime Function(int year, int month, int day, int hour) at,
}) => switch (s.view) {
      CalendarView.agenda =>
        '${l10n.calendarAgendaRange(calendarAgendaDays)}'
            ' · ${format.shortDate(at(s.anchor.year, s.anchor.month, s.anchor.day, 12))}',
      CalendarView.week => () {
          final end = DateTime(s.weekStart.year, s.weekStart.month, s.weekStart.day + 6);
          return '${format.shortDate(at(s.weekStart.year, s.weekStart.month, s.weekStart.day, 12))}'
              ' – ${format.shortDate(at(end.year, end.month, end.day, 12))}';
        }(),
      CalendarView.month => format.dates(DateShape.monthYear).format(s.anchor),
    };
