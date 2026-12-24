// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days of the week in the timetable's sheet (session_timetable_fields.dart).
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import 'session_timetable_sheet_draft.dart';

/// The days of the week, all seven in view at every width: several for a new class, one for an entry that exists and for a
/// course.
class TimetableDayField extends StatelessWidget {
  const TimetableDayField({super.key, required this.draft, required this.days, required this.refresh});

  final TimetableSheetDraft draft;
  final List<({int weekday, String name})> days;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(context.l10n.sessionTimetableWeekday, style: Theme.of(context).textTheme.titleSmall),
      AppFilterChips<int>(
        key: const ValueKey('session-timetable-days'),
        choices: [
          for (final day in days)
            AppChoice(value: day.weekday, label: day.name, key: ValueKey('session-timetable-day-${day.weekday}')),
        ],
        selected: draft.weekdays,
        onToggled: (weekday) {
          FormErrorsScope.maybeOf(context)?.onEdit('weekdays');
          draft.tapDay(weekday);
          refresh();
        },
      ),
      const FieldProblem(key: ValueKey('session-timetable-weekdays-error'), fieldKey: 'weekdays'),
    ],
  );
}
