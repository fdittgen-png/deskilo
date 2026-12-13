// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../desk_calendar/desk_calendar.dart' show DeskView;
import 'desk_planner.dart';

/// Agenda lists the same business week as the resource grid.
DeskView plannerPeriod(PlannerView view) => switch (view) {
  PlannerView.day => DeskView.day,
  PlannerView.month => DeskView.month,
  PlannerView.week || PlannerView.agenda => DeskView.week,
};

class PlannerViewControl extends StatelessWidget {
  const PlannerViewControl({super.key, required this.view, required this.onSelect});

  final PlannerView view;
  final ValueChanged<PlannerView> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SegmentedButton<PlannerView>(
      key: const ValueKey('planner-view'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: PlannerView.day, label: Text(l10n.calendarDay)),
        ButtonSegment(value: PlannerView.week, label: Text(l10n.calendarViewWeek)),
        ButtonSegment(value: PlannerView.month, label: Text(l10n.reserveMonthView)),
        ButtonSegment(value: PlannerView.agenda, label: Text(l10n.calendarViewAgenda)),
      ],
      selected: {view},
      onSelectionChanged: (views) => onSelect(views.first),
    );
  }
}
