// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #818 -- the views' step bar: the arrows and the label of what is on screen ("Next 30 days · 2 Sep",
// "1 – 7 Sep", "September 2026"); the label opens a date picker that jumps the anchor. #4746 -- apart from the
// hub's state, which owns the selection.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_format.dart';
import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/time/workspace_time.dart';
import '../../../../../core/ui/calendar/calendar_view.dart';

class CalendarStepBar extends ConsumerWidget {
  const CalendarStepBar({super.key, required this.selection, required this.onStep, required this.onJump});

  final CalendarSelection selection;

  /// -1 or 1: one view back or forward.
  final ValueChanged<int> onStep;
  final VoidCallback onJump;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = ref.watch(appFormatProvider);
    final s = selection;
    final label = switch (s.view) {
      CalendarView.agenda =>
        '${l10n.calendarAgendaRange(calendarAgendaDays)}'
            ' · ${format.shortDate(WorkspaceTime.at(s.anchor.year, s.anchor.month, s.anchor.day, 12))}',
      CalendarView.week => () {
          final end = DateTime(s.weekStart.year, s.weekStart.month, s.weekStart.day + 6);
          return '${format.shortDate(WorkspaceTime.at(s.weekStart.year, s.weekStart.month, s.weekStart.day, 12))}'
              ' – ${format.shortDate(WorkspaceTime.at(end.year, end.month, end.day, 12))}';
        }(),
      CalendarView.month => format.dates(DateShape.monthYear).format(s.anchor),
    };
    return Row(children: [
      IconButton(
        key: const ValueKey('calendar-prev'),
        tooltip: l10n.calendarPrevious,
        icon: const Icon(Icons.chevron_left),
        onPressed: () => onStep(-1),
      ),
      Expanded(
        child: TextButton(
          key: const ValueKey('calendar-date-button'),
          onPressed: onJump,
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
      ),
      IconButton(
        key: const ValueKey('calendar-next'),
        tooltip: l10n.calendarNext,
        icon: const Icon(Icons.chevron_right),
        onPressed: () => onStep(1),
      ),
    ]);
  }
}
