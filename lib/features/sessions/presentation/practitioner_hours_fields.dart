// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- a practitioner's hours, in the practitioner's sheet: the lines of their week (days, from, to) and
// the dated exceptions to it (a date, from, to, and whether they work then or not). A new line has the business's working
// day on the first day it opens that has no hours yet; the rules are PractitionerHours's, shown under the line they hold for.
import 'package:flutter/material.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/work_hours.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/help_row.dart';
import '../../../core/ui/kit/field_pair.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_resources.dart';
import '../domain/worked_week.dart';

/// One dated exception as it is being written: its date may not be chosen yet.
typedef _ExceptionRow = ({
  DateTime? day,
  int startMinute,
  int endMinute,
  bool available,
});

/// What the hours fields hold while the sheet is open; the sheet reads [hours] and [exceptions] when it saves.
class PractitionerHoursDraft extends ChangeNotifier {
  /// [work] is the business's working day, [openWeekdays] the days it opens, [firstDay] the reader's first day of the
  /// week (1 Monday .. 7 Sunday).
  PractitionerHoursDraft({
    required this.work,
    required this.openWeekdays,
    required this.firstDay,
    List<WeeklyHours> hours = const [],
    List<HoursException> exceptions = const [],
  }) : _lines = weekLinesOf(hours),
       _exceptions = [
         for (final e in exceptions)
           (
             day: e.day,
             startMinute: e.startMinute,
             endMinute: e.endMinute,
             available: e.available,
           ),
       ];

  final WorkHours work;
  final List<int> openWeekdays;
  final int firstDay;
  final List<WeekLine> _lines;
  final List<_ExceptionRow> _exceptions;

  /// The week as it is saved: one span for each day.
  List<WeeklyHours> get weekly => weeklyHoursOf(_lines);

  /// The week as it is written: one line for the days with the same hours.
  List<WeekLine> get lines => List.unmodifiable(_lines);
  List<_ExceptionRow> get _rows => List.unmodifiable(_exceptions);

  /// Adds a line over the business's working day, on the first day of the reader's week that the business opens and that
  /// has no hours yet; on no day once all of them have.
  void addWeekly() {
    final taken = {for (final line in _lines) ...line.days};
    final next = [
      for (var i = 0; i < 7; i++) (firstDay - 1 + i) % 7 + 1,
    ].where((day) => openWeekdays.contains(day) && !taken.contains(day)).firstOrNull;
    _lines.add((
      days: {?next},
      startMinute: work.startMinutes,
      endMinute: work.endMinutes,
    ));
    notifyListeners();
  }

  /// Gives the line [index] other hours.
  void setTimes(int index, int startMinute, int endMinute) {
    _lines[index] = (days: _lines[index].days, startMinute: startMinute, endMinute: endMinute);
    notifyListeners();
  }

  /// Puts [weekday] on the line [index], or takes it off.
  void toggleDay(int index, int weekday) {
    final (:days, :startMinute, :endMinute) = _lines[index];
    _lines[index] = (
      days: days.contains(weekday) ? days.difference({weekday}) : {...days, weekday},
      startMinute: startMinute,
      endMinute: endMinute,
    );
    notifyListeners();
  }

  /// Takes the line [index] out of the week.
  void removeWeekly(int index) {
    _lines.removeAt(index);
    notifyListeners();
  }

  /// Adds an exception with no date yet, over the business's working day, as a day not worked.
  void addException() {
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

  /// The problems of the lines of the week, by their index.
  Map<int, HoursProblem> get weeklyProblems => weekLineProblems(_lines);

  /// The lines of the week on no day, by index.
  Set<int> get dayless => {
    for (final (i, line) in _lines.indexed)
      if (line.days.isEmpty) i,
  };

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
      weeklyProblems.isEmpty && dayless.isEmpty && exceptionProblems.isEmpty && undated.isEmpty;

  /// #4804 -- whether a save was tried: an exception just added shows no "date required" before it.
  bool get checked => _checked;
  bool _checked = false;

  /// A save is tried: from now on an exception without a date says so. Whether the hours may be saved.
  bool check() {
    if (!_checked) {
      _checked = true;
      notifyListeners();
    }
    return valid;
  }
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
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final exceptionProblems = draft.exceptionProblems;
        final rows = draft._rows;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormGap(),
            HelpRow(
              title: l10n.sessionHoursWeekly,
              topic: l10n.sessionHoursWeekly,
              anchor: HelpAnchor.sessionPractitionerHours,
            ),
            const FormGap.small(),
            WeeklyHoursFields(draft: draft, none: l10n.sessionHoursNone),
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
                  error: draft.checked && draft.undated.contains(i)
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
}

/// The lines of a week, each with its days, its from and to: the practitioner's own, or those of one engagement.
class WeeklyHoursFields extends StatelessWidget {
  const WeeklyHoursFields({super.key, required this.draft, required this.none, this.keyPrefix = 'practitioner-hours'});

  final PractitionerHoursDraft draft;

  /// What a week without a span says.
  final String none;

  /// What the keys of the spans begin with.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, days = _days(context);
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final problems = draft.weeklyProblems, dayless = draft.checked ? draft.dayless : const <int>{};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (draft.lines.isEmpty)
              Text(
                none,
                key: ValueKey('$keyPrefix-none'),
              ),
            for (final (i, line) in draft.lines.indexed)
              _SpanRow(
                keyPrefix: '$keyPrefix-$i',
                lead: AppFilterChips<int>(
                  key: ValueKey('$keyPrefix-$i-day'),
                  choices: [
                    for (final day in days)
                      AppChoice(
                        value: day.weekday,
                        label: day.name,
                        key: ValueKey(
                          '$keyPrefix-$i-day-${day.weekday}',
                        ),
                      ),
                  ],
                  selected: line.days,
                  onToggled: (day) => draft.toggleDay(i, day),
                ),
                startMinute: line.startMinute,
                endMinute: line.endMinute,
                onTimes: (start, end) => draft.setTimes(i, start, end),
                onRemove: () => draft.removeWeekly(i),
                note: _closedNote(l10n, [
                  for (final day in days)
                    if (line.days.contains(day.weekday) && !draft.openWeekdays.contains(day.weekday)) day.name,
                ]),
                error: switch (problems[i]) {
                  final problem? => _problemText(l10n, problem),
                  null => dayless.contains(i) ? l10n.sessionHoursDayRequired : null,
                },
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: ValueKey('$keyPrefix-add'),
                onPressed: draft.addWeekly,
                icon: const Icon(Icons.add),
                label: Text(l10n.sessionHoursAdd),
              ),
            ),
          ],
        );
      },
    );
  }

  /// What a line says of its days on which the business is [closed]: it is kept as it is written; null for none.
  static String? _closedNote(AppLocalizations l10n, List<String> closed) =>
      closed.isEmpty ? null : l10n.sessionHoursOnClosedDay(closed.join(', '));

  /// The days of the week in the reader's order, each with its number (1 Monday .. 7 Sunday) and its name.
  static List<({int weekday, String name})> _days(BuildContext context) {
    final format = appFormatOf(context);
    final first = weekStartOf(format);
    return [
      for (final (i, h) in weekdayHeaders(format).indexed)
        (weekday: (first - 1 + i) % 7 + 1, name: h.full),
    ];
  }
}

/// #4804 -- midnight at the end of a day (24:00), and the time a span untied from it ends at instead.
const _endOfDay = 24 * 60;
const _lateEvening = 23 * 60;

/// One span: what leads it (days or a date), its from and to, what stands below them, a note on it, and its problem.
class _SpanRow extends StatelessWidget {
  const _SpanRow({
    required this.keyPrefix,
    required this.lead,
    required this.startMinute,
    required this.endMinute,
    required this.onTimes,
    required this.onRemove,
    this.below,
    this.note,
    this.error,
  });

  final String keyPrefix;
  final Widget lead;
  final Widget? below;
  final int startMinute;
  final int endMinute;
  final void Function(int start, int end) onTimes;
  final VoidCallback onRemove;

  /// What is worth knowing about the span and keeps nobody from saving it.
  final String? note;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    // #4804 -- a span may end at midnight, the end of the day, which no clock time names
    String clock(int minute) => minute >= _endOfDay
        ? l10n.sessionHoursEndOfDay
        : format.timeOfDay(minute);
    Future<int?> pick(int minute) async {
      final shown = minute >= _endOfDay ? _endOfDay - 1 : minute;
      final picked = await showAppTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: shown ~/ 60, minute: shown % 60),
      );
      return picked == null ? null : picked.hour * 60 + picked.minute;
    }

    // #4794 -- a span is the kit's card (a hairline border, no shadow), a gap below each; its problem under it as a
    // field's is
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: AppSpacing.sm),
      child: KitCard(
        key: ValueKey(keyPrefix),
        padding: AppSpacing.smAll,
        // the box's row draws its ink on this, inside the card
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: lead),
                  IconButton(
                    key: ValueKey('$keyPrefix-remove'),
                    tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: onRemove,
                  ),
                ],
              ),
              ?below,
              FieldPair(
                labels: (l10n.sessionHoursFrom(clock(startMinute)), l10n.sessionHoursTo(clock(endMinute))),
                first: TextButton(
                  key: ValueKey('$keyPrefix-start'),
                  onPressed: () async {
                    final start = await pick(startMinute);
                    if (start != null) onTimes(start, endMinute);
                  },
                  child: Text(l10n.sessionHoursFrom(clock(startMinute))),
                ),
                second: TextButton(
                  key: ValueKey('$keyPrefix-end'),
                  onPressed: () async {
                    final end = await pick(endMinute);
                    if (end != null) onTimes(startMinute, end);
                  },
                  child: Text(l10n.sessionHoursTo(clock(endMinute))),
                ),
              ),
              AppCheckbox(
                key: ValueKey('$keyPrefix-end-of-day'),
                value: endMinute >= _endOfDay,
                title: l10n.sessionHoursUntilEndOfDay,
                onChanged: (on) => onTimes(startMinute, on ? _endOfDay : _lateEvening),
              ),
              if (note case final note?)
                Padding(
                  padding: AppSpacing.smH,
                  child: Text(note, key: ValueKey('$keyPrefix-note'), style: Theme.of(context).textTheme.bodySmall),
                ),
              if (error case final error?) FieldProblem(key: ValueKey('$keyPrefix-problem'), text: error),
            ],
          ),
        ),
      ),
    );
  }
}
