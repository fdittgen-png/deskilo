// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #818 -- the month grid or the week strip of the calendar hub, fed by the page's markers. #4746 -- apart from
// the hub's state, which owns the selection.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/calendar/calendar_item.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/ui/calendar/calendar_month_grid.dart';
import '../../../../../core/ui/calendar/calendar_view.dart';
import '../../../../../core/ui/calendar/calendar_week_strip.dart';
import 'calendar_hub_rules.dart';

class CalendarDayPicker extends ConsumerWidget {
  const CalendarDayPicker({
    super.key,
    required this.selection,
    required this.page,
    required this.today,
    required this.isDayOpen,
    required this.onSelect,
    required this.dayOf,
  });

  final CalendarSelection selection;

  /// The page on screen; null while it loads (no markers yet).
  final CalendarPage? page;
  final DateTime today;

  /// Null while the opening days are unknown: no day is muted.
  final bool Function(DateTime day)? isDayOpen;
  final ValueChanged<DateTime> onSelect;

  /// The day a moment falls on, in the workspace's calendar.
  final DateTime Function(DateTime at) dayOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final markers = calendarDayMarkers(page?.items ?? const <CalendarItem>[], dayOf);
    final format = ref.watch(appFormatProvider);
    final s = selection;
    return switch (s.view) {
      CalendarView.month => CalendarMonthGrid(
          month: s.monthStart,
          selectedDay: s.anchor,
          today: today,
          groupsByDay: markers.groups,
          isDayOpen: isDayOpen,
          locale: format.locale,
          onSelect: onSelect,
        ),
      CalendarView.week => CalendarWeekStrip(
          weekStart: s.weekStart,
          selectedDay: s.anchor,
          today: today,
          groupsByDay: markers.groups,
          countsByDay: markers.counts,
          isDayOpen: isDayOpen,
          locale: format.locale,
          onSelect: onSelect,
        ),
      CalendarView.agenda => const SizedBox.shrink(),
    };
  }
}
