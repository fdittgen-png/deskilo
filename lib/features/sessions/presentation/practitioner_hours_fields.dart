// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- a practitioner's hours, in the practitioner's sheet: the spans of their week (a day, from, to) and
// the dated exceptions to it (a date, from, to, and whether they work then or not). A new span starts on the business's
// working day, the first on the reader's first day of the week; the rules are PractitionerHours's, shown under the span they hold for.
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

/// One dated exception as it is being written: its date may not be chosen yet.
typedef _ExceptionRow = ({
  DateTime? day,
  int startMinute,
  int endMinute,
  bool available,
});

/// What the hours fields hold while the sheet is open; the sheet reads [hours] and [exceptions] when it saves.
class PractitionerHoursDraft extends ChangeNotifier {
  /// [work] is the business's working day, [firstDay] the reader's first day of the week (1 Monday .. 7 Sunday).
  PractitionerHoursDraft({
    required this.work,
    required this.firstDay,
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

  final WorkHours work;
  final int firstDay;
  final List<WeeklyHours> _weekly;
  final List<_ExceptionRow> _exceptions;

  List<WeeklyHours> get weekly => List.unmodifiable(_weekly);
  List<_ExceptionRow> get _rows => List.unmodifiable(_exceptions);

  /// Adds a span on the day after the last one (the reader's first day for the first), over the business's working day.
  void addWeekly() {
    final day = _weekly.isEmpty ? firstDay : _weekly.last.weekday % 7 + 1;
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

/// The spans of a week, each with its day, its from and to: the practitioner's own, or those of one engagement.
class WeeklyHoursFields extends StatelessWidget {
  const WeeklyHoursFields({super.key, required this.draft, required this.none, this.keyPrefix = 'practitioner-hours'});

  final PractitionerHoursDraft draft;

  /// What a week without a span says.
  final String none;

  /// What the keys of the spans begin with.
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final problems = draft.weeklyProblems;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (draft.weekly.isEmpty)
              Text(
                none,
                key: ValueKey('$keyPrefix-none'),
              ),
            for (final (i, span) in draft.weekly.indexed)
              _SpanRow(
                keyPrefix: '$keyPrefix-$i',
                lead: AppChoiceChips<int>(
                  key: ValueKey('$keyPrefix-$i-day'),
                  choices: [
                    for (final day in _days(context))
                      AppChoice(
                        value: day.weekday,
                        label: day.name,
                        key: ValueKey(
                          '$keyPrefix-$i-day-${day.weekday}',
                        ),
                      ),
                  ],
                  selected: span.weekday,
                  onSelected: (d) => draft.setWeekly(i, (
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
                error: problems[i] == null
                    ? null
                    : _problemText(l10n, problems[i]!),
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
    // #4804 -- a span may end at midnight, the end of the day, which no clock time names
    String clock(int minute) => minute >= _endOfDay
        ? l10n.sessionHoursEndOfDay
        : material.formatTimeOfDay(TimeOfDay(hour: minute ~/ 60, minute: minute % 60));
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
                    tooltip: material.deleteButtonTooltip,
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
              if (error case final error?) FieldProblem(key: ValueKey('$keyPrefix-problem'), text: error),
            ],
          ),
        ),
      ),
    );
  }
}
