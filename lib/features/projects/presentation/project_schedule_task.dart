// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of one task of a schedule: what is to be done, how many working days it takes (none: a milestone), what it
// starts after, the day it is wished or promised for, and the days it really took. Only tasks that do not wait for it
// already are offered to wait for, so the form never makes a circle.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:schedule_board/schedule_board.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/board/board_zones.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_schedule.dart';

/// The form's fields, by the key each shows its problem under.
const _title = 'title', _days = 'days', _phase = 'phase', _doneTo = 'done_to';

/// The most a task may take, as the server has it.
const _mostDays = 2000;

/// Opens the form of [task] of [schedule], or of a new one. [file] saves what it was changed to, through the form's own
/// scope since the page may be built again under it, and answers why it could not; [onRemove] takes the task out once the
/// form is closed.
Future<void> openScheduleTask(
  BuildContext context, {
  required ProjectSchedule schedule,
  required TaskWithLinks? task,
  required Future<String?> Function(WidgetRef ref, ScheduleChange change) file,
  required VoidCallback? onRemove,
}) async {
  final l10n = context.l10n, save = MaterialLocalizations.of(context).saveButtonLabel;
  final editor = _TaskEditor(schedule, task);
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: task == null ? l10n.projectScheduleNewTask : l10n.projectScheduleChangeTask,
      submitLabel: save,
      submitKey: const ValueKey('schedule-task-save'),
      onDispose: editor.fields.dispose,
      validate: () => editor.problems(l10n),
      onSubmit: () => file(ref, ScheduleChange(before: task, after: editor.edited)),
      builder: (context, refresh) => [
        ..._fields(context, editor, refresh),
        if (onRemove != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('schedule-task-remove'),
              onPressed: () {
                Navigator.pop(context, false);
                onRemove();
              },
              icon: const Icon(Icons.delete_outline),
              label: Text(l10n.projectScheduleRemove),
            ),
          ),
      ],
    ),
  );
}

/// What is typed so far.
class _TaskEditor {
  _TaskEditor(this.schedule, this.before)
    : fields = FormControllers({
        _title: before?.task.title ?? '',
        _days: before == null ? '' : '${before.task.days}',
        _phase: before?.task.phase ?? '',
      }),
      id = before?.task.id ?? newRequestId(),
      notBefore = before?.task.notBefore,
      promised = before?.task.promised,
      doneFrom = before?.task.done?.first,
      doneTo = before?.task.done?.last {
    for (final link in before?.links ?? const <TaskLink>[]) {
      if (link.to == id) after[link.from] = link;
    }
  }

  final ProjectSchedule schedule;
  final TaskWithLinks? before;
  final String id;
  final FormControllers fields;

  /// What it waits for, by the task's id.
  final after = <String, TaskLink>{};
  Day? notBefore, promised, doneFrom, doneTo;

  /// The working days typed; null while that is no number.
  int? get days => int.tryParse(fields.text(_days).trim());
  /// Whether the days typed make it a milestone.
  bool get isMilestone => days == 0;

  /// The plan as it was read, to see what would close a circle.
  late final _open = schedule.draft((_) => true);

  /// The tasks it can still be made to wait for.
  List<ScheduleTask> get offered => [
    for (final other in schedule.tasks)
      if (other.id != id && !after.containsKey(other.id) && !_open.closesLoop(TaskLink(other.id, id))) other,
  ];

  /// What is wrong with what was typed, by the field that shows it.
  Map<String, String> problems(AppLocalizations l10n) => {
    if (fields.text(_title).trim().isEmpty) _title: l10n.projectsRequired,
    if (days case final days when days == null || days < 0 || days > _mostDays) _days: l10n.projectScheduleDaysProblem,
    if (_doneProblem) _doneTo: l10n.projectScheduleDoneProblem,
  };

  /// Whether only one real day was given, or the end before the beginning.
  bool get _doneProblem => switch ((doneFrom, doneTo)) {
    (null, null) => false,
    (final from?, final to?) => to < from,
    _ => true,
  };

  /// The task as typed, with its links.
  TaskWithLinks get edited => (
    task: ScheduleTask(
      id: id,
      title: fields.text(_title).trim(),
      phase: fields.text(_phase).trim(),
      days: days!,
      notBefore: notBefore,
      promised: isMilestone ? promised : null,
      done: switch ((doneFrom, doneTo)) {
        (final from?, final to?) => DayRange(from, to),
        _ => null,
      },
      revision: before?.task.revision,
    ),
    // what waits for it goes on waiting
    links: [...?before?.links.where((link) => link.from == id), ...after.values],
  );
}

/// The form's fields over [editor]; [refresh] draws them again after a choice that adds or takes away one.
List<Widget> _fields(BuildContext context, _TaskEditor editor, VoidCallback refresh) {
  final l10n = context.l10n, offered = editor.offered;
  Widget day(String name, String label, Day? value, ValueChanged<Day?> onChanged, {String? fieldKey}) => AppDateField(
    key: ValueKey('schedule-task-$name'),
    fieldKey: fieldKey,
    label: label,
    value: value?.date,
    onChanged: (read) => onChanged(switch (read.date) {
      final date? => Day.fromDate(date),
      null => null,
    }),
  );
  return [
    AppTextField(
      key: const ValueKey('schedule-task-title'),
      controller: editor.fields[_title],
      fieldKey: _title,
      label: l10n.projectScheduleFieldTitle,
      maxLength: TextLimits.projectTaskTitle,
      textCapitalization: TextCapitalization.sentences,
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('schedule-task-days'),
      controller: editor.fields[_days],
      fieldKey: _days,
      label: l10n.projectScheduleFieldDays,
      helper: l10n.projectScheduleFieldDaysHelp,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => refresh(),
    ),
    const FormGap(),
    AppTextField(
      key: const ValueKey('schedule-task-phase'),
      controller: editor.fields[_phase],
      label: l10n.projectScheduleFieldPhase,
      maxLength: TextLimits.projectTaskPhase,
      textCapitalization: TextCapitalization.sentences,
    ),
    const FormGap(),
    if (offered.isNotEmpty)
      AppDropdownField<String?>(
        // another field each time one was chosen: it always offers what is left
        key: ValueKey('schedule-task-after-${editor.after.length}'),
        label: l10n.projectScheduleFieldAfter,
        items: [for (final other in offered) (other.id, other.title)],
        onChanged: (id) {
          if (id != null) editor.after[id] = TaskLink(id, editor.id);
          refresh();
        },
      ),
    Wrap(
      spacing: AppSpacing.sm,
      children: [
        for (final id in editor.after.keys)
          InputChip(
            key: ValueKey('schedule-task-waits-$id'),
            label: Text(editor.schedule.task(id)?.title ?? ''),
            onDeleted: () {
              editor.after.remove(id);
              refresh();
            },
          ),
      ],
    ),
    const FormGap(),
    day('not-before', l10n.projectScheduleFieldNotBefore, editor.notBefore, (day) => editor.notBefore = day),
    const FormGap(),
    if (editor.isMilestone) ...[
      day('promised', l10n.projectScheduleFieldPromised, editor.promised, (day) => editor.promised = day),
      const FormGap(),
    ],
    day('done-from', l10n.projectScheduleFieldDoneFrom, editor.doneFrom, (day) => editor.doneFrom = day),
    const FormGap(),
    day('done-to', l10n.projectScheduleFieldDoneTo, editor.doneTo, (day) => editor.doneTo = day, fieldKey: _doneTo),
  ];
}
