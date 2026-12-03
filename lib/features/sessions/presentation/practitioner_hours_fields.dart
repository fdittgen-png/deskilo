// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- a practitioner's hours, in the practitioner's sheet: the spans of their week (a day, from, to) and
// the dated exceptions to it (a date, from, to, and whether they work then or not). A new span starts on the business's
// working day (WorkHours); the rules are PractitionerHours's, shown under the span they hold for.
import 'package:flutter/material.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/work_hours.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_resources.dart';

/// One dated exception as it is being written: its date may not be chosen yet.
typedef _ExceptionRow = ({
  DateTime? day,
  int startMinute,
  int endMinute,
  bool available,
});

/// What the hours fields hold while the sheet is open; the sheet reads [hours] and [exceptions] when it saves.
class PractitionerHoursDraft extends ChangeNotifier {
  PractitionerHoursDraft({
    List<WeeklyHours> hours = const [],
    List<HoursException> exceptions = const [],
  }) : _weekly = [...hours],
       _exceptions = [
         for (final e in exceptions)
           (
             day: e.day,
             startMinute: e.startMinute,
             endMinute: e.endMinute,
             available: e.available,
           ),
       ];

  final List<WeeklyHours> _weekly;
  final List<_ExceptionRow> _exceptions;

  List<WeeklyHours> get weekly => List.unmodifiable(_weekly);
  List<_ExceptionRow> get _rows => List.unmodifiable(_exceptions);

  /// Adds a span on the day after the last one (Monday first), over the business's working day.
  void addWeekly() {
    final work = WorkHours.current;
    final day = _weekly.isEmpty
        ? DateTime.monday
        : _weekly.last.weekday % 7 + 1;
    _weekly.add((
      weekday: day,
      startMinute: work.startMinutes,
      endMinute: work.endMinutes,
    ));
    notifyListeners();
  }

  void setWeekly(int index, WeeklyHours span) {
    _weekly[index] = span;
    notifyListeners();
  }

  void removeWeekly(int index) {
    _weekly.removeAt(index);
    notifyListeners();
  }

  /// Adds an exception with no date yet, over the business's working day, as a day not worked.
  void addException() {
    final work = WorkHours.current;
    _exceptions.add((
      day: null,
      startMinute: work.startMinutes,
      endMinute: work.endMinutes,
      available: false,
    ));
    notifyListeners();
  }

  void _setException(int index, _ExceptionRow row) {
    _exceptions[index] = row;
    notifyListeners();
  }

  void removeException(int index) {
    _exceptions.removeAt(index);
    notifyListeners();
  }

  /// The exceptions with a date, as they are saved.
  List<HoursException> get exceptions => [
    for (final e in _exceptions)
      if (e.day case final day?)
        (
          day: day,
          startMinute: e.startMinute,
          endMinute: e.endMinute,
          available: e.available,
        ),
  ];

  Map<int, HoursProblem> get weeklyProblems =>
      PractitionerHours.weeklyProblems(_weekly);

  /// The problems of the exceptions, by their index among all of them (one without a date is its own problem).
  Map<int, HoursProblem> get exceptionProblems {
    final dated = [
      for (var i = 0; i < _exceptions.length; i++)
        if (_exceptions[i].day != null) i,
    ];
    final problems = PractitionerHours.exceptionProblems(exceptions);
    return {for (final e in problems.entries) dated[e.key]: e.value};
  }

  /// The exceptions with no date yet, by index.
  Set<int> get undated => {
    for (var i = 0; i < _exceptions.length; i++)
      if (_exceptions[i].day == null) i,
  };

  /// Whether the hours may be saved as they stand.
  bool get valid =>
      weeklyProblems.isEmpty && exceptionProblems.isEmpty && undated.isEmpty;
}

String _problemText(AppLocalizations l10n, HoursProblem problem) =>
    switch (problem) {
      HoursProblem.endNotAfterStart => l10n.sessionHoursEndNotAfterStart,
      HoursProblem.overlap => l10n.sessionHoursOverlap,
    };

/// The hours fields of the practitioner's sheet.
class PractitionerHoursFields extends StatelessWidget {
  const PractitionerHoursFields({super.key, required this.draft});

  final PractitionerHoursDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final titleStyle = Theme.of(context).textTheme.titleSmall;
    final dayNames = _weekdayNames(context);
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final weeklyProblems = draft.weeklyProblems;
        final exceptionProblems = draft.exceptionProblems;
        final rows = draft._rows;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormGap(),
            HelpDotTitle(
              l10n.sessionHoursWeekly,
              l10n.sessionHoursWeekly,
              anchor: HelpAnchor.sessionPractitionerHours,
              style: titleStyle,
            ),
            const FormGap.small(),
            if (draft.weekly.isEmpty)
              Text(
                l10n.sessionHoursNone,
                key: const ValueKey('practitioner-hours-none'),
              ),
            for (final (i, span) in draft.weekly.indexed)
              _SpanRow(
                keyPrefix: 'practitioner-hours-$i',
                lead: DropdownButtonFormField<int>(
                  key: ValueKey('practitioner-hours-$i-day'),
                  initialValue: span.weekday,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n.sessionHoursWeekday,
                  ),
                  items: [
                    for (var d = 1; d <= 7; d++)
                      DropdownMenuItem(value: d, child: Text(dayNames[d - 1])),
                  ],
                  onChanged: (d) => d == null
                      ? null
                      : draft.setWeekly(i, (
                          weekday: d,
                          startMinute: span.startMinute,
                          endMinute: span.endMinute,
                        )),
                ),
                startMinute: span.startMinute,
                endMinute: span.endMinute,
                onTimes: (start, end) => draft.setWeekly(i, (
                  weekday: span.weekday,
                  startMinute: start,
                  endMinute: end,
                )),
                onRemove: () => draft.removeWeekly(i),
                error: weeklyProblems[i] == null
                    ? null
                    : _problemText(l10n, weeklyProblems[i]!),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('practitioner-hours-add'),
                onPressed: draft.addWeekly,
                icon: const Icon(Icons.add),
                label: Text(l10n.sessionHoursAdd),
              ),
            ),
            const FormGap(),
            Text(l10n.sessionHoursExceptions, style: titleStyle),
            const FormGap.small(),
            for (final (i, row) in rows.indexed)
              _SpanRow(
                keyPrefix: 'practitioner-exception-$i',
                lead: AppDateField(
                  key: ValueKey('practitioner-exception-$i-date'),
                  label: l10n.sessionHoursExceptionDate,
                  value: row.day,
                  isRequired: true,
                  error: draft.undated.contains(i)
                      ? l10n.sessionHoursDateRequired
                      : null,
                  onChanged: (read) => draft._setException(i, (
                    day: read.date,
                    startMinute: row.startMinute,
                    endMinute: row.endMinute,
                    available: row.available,
                  )),
                ),
                below: AppSwitchRow(
                  key: ValueKey('practitioner-exception-$i-available'),
                  title: l10n.sessionHoursExceptionWorks,
                  value: row.available,
                  onChanged: (v) => draft._setException(i, (
                    day: row.day,
                    startMinute: row.startMinute,
                    endMinute: row.endMinute,
                    available: v,
                  )),
                ),
                startMinute: row.startMinute,
                endMinute: row.endMinute,
                onTimes: (start, end) => draft._setException(i, (
                  day: row.day,
                  startMinute: start,
                  endMinute: end,
                  available: row.available,
                )),
                onRemove: () => draft.removeException(i),
                error: exceptionProblems[i] == null
                    ? null
                    : _problemText(l10n, exceptionProblems[i]!),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('practitioner-exception-add'),
                onPressed: draft.addException,
                icon: const Icon(Icons.add),
                label: Text(l10n.sessionHoursExceptionAdd),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The names of the days, Monday (1) first.
  static List<String> _weekdayNames(BuildContext context) {
    final headers = weekdayHeaders(appFormatOf(context));
    final first = weekStartOf(appFormatOf(context));
    // headers start on the reader's first day; put Monday first
    return [for (var d = 1; d <= 7; d++) headers[(d - first + 7) % 7].full];
  }
}

/// One span: what leads it (a day or a date), its from and to, what stands below them, and its problem.
class _SpanRow extends StatelessWidget {
  const _SpanRow({
    required this.keyPrefix,
    required this.lead,
    required this.startMinute,
    required this.endMinute,
    required this.onTimes,
    required this.onRemove,
    this.below,
    this.error,
  });

  final String keyPrefix;
  final Widget lead;
  final Widget? below;
  final int startMinute;
  final int endMinute;
  final void Function(int start, int end) onTimes;
  final VoidCallback onRemove;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    String clock(int minute) => material.formatTimeOfDay(
      TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    Future<int?> pick(int minute) async {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      );
      return picked == null ? null : picked.hour * 60 + picked.minute;
    }

    return Card(
      key: ValueKey(keyPrefix),
      child: Padding(
        padding: AppSpacing.smAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: lead),
                IconButton(
                  key: ValueKey('$keyPrefix-remove'),
                  tooltip: material.deleteButtonTooltip,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onRemove,
                ),
              ],
            ),
            ?below,
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    key: ValueKey('$keyPrefix-start'),
                    onPressed: () async {
                      final start = await pick(startMinute);
                      if (start != null) onTimes(start, endMinute);
                    },
                    child: Text(l10n.sessionHoursFrom(clock(startMinute))),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    key: ValueKey('$keyPrefix-end'),
                    onPressed: () async {
                      final end = await pick(endMinute);
                      if (end != null) onTimes(startMinute, end);
                    },
                    child: Text(l10n.sessionHoursTo(clock(endMinute))),
                  ),
                ),
              ],
            ),
            if (error case final error?)
              Text(
                error,
                key: ValueKey('$keyPrefix-problem'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}
