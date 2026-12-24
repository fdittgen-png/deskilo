// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days of the week in the timetable's sheet (session_timetable_fields.dart).
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/task_session.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import 'session_timetable_sheet_draft.dart';

/// The days of the week in one row that scrolls where it is wider than the sheet: several for a new class, one for an
/// entry that exists and for a course.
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
      EdgeFadeScroll(
        key: const ValueKey('session-timetable-days'),
        child: Row(
          children: [
            for (final day in days)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                child: FilterChip(
                  key: ValueKey('session-timetable-day-${day.weekday}'),
                  label: Text(day.name),
                  selected: draft.weekdays.contains(day.weekday),
                  onSelected: (_) {
                    TaskSession.maybeOf(context)?.markChanged();
                    FormErrorsScope.maybeOf(context)?.onEdit('weekdays');
                    draft.tapDay(day.weekday);
                    refresh();
                  },
                ),
              ),
          ],
        ),
      ),
      const FieldProblem(key: ValueKey('session-timetable-weekdays-error'), fieldKey: 'weekdays'),
    ],
  );
}
