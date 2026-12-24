// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The schedule of a project through its one server door, `project_schedule_v1(w, op, data)`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:schedule_board_core/schedule_board_core.dart';

import '../domain/project_schedule.dart';
import 'project_command.dart';

const _context = 'project_schedule_v1';

const _kinds = {
  'finish_start': LinkKind.finishToStart,
  'start_start': LinkKind.startToStart,
  'finish_finish': LinkKind.finishToFinish,
  'start_finish': LinkKind.startToFinish,
};
final _wires = {for (final MapEntry(:key, :value) in _kinds.entries) value: key};

/// Reads and changes the schedules of one workspace through [_run].
class ProjectScheduleRepository {
  const ProjectScheduleRepository(this._run);

  final ProjectCommand _run;

  Future<ProjectSchedule> read(String workspace, String project) async {
    final r = JsonReader.of(await _run(workspace, 'read', {'project': project}), context: _context);
    return ProjectSchedule(
      title: r.string('title'),
      starts: _day(r, 'starts')!,
      ends: _day(r, 'ends'),
      tasks: r.objects('tasks', _task),
      links: r.objects('links', _link),
    );
  }

  /// Files [change] of a task of [project], and answers the change that takes it back.
  Future<ScheduleChange> file(String workspace, String project, ScheduleChange change) async {
    final after = change.after;
    if (after == null) {
      final gone = change.before!.task;
      await _run(workspace, 'remove', {'project': project, 'id': gone.id, 'revision': gone.revision});
      return change.backFrom(null);
    }
    final task = after.task;
    final filed = await _run(workspace, 'put', {
      'project': project,
      'id': task.id,
      'title': task.title,
      'phase': task.phase,
      'days': task.days,
      'not_before': task.notBefore?.iso,
      'promised': task.promised?.iso,
      'done_from': task.done?.first.iso,
      'done_to': task.done?.last.iso,
      'revision': change.before?.task.revision,
      'links': [
        for (final link in after.links) {'from': link.from, 'to': link.to, 'kind': _wires[link.kind], 'lag': link.lag},
      ],
    });
    return change.backFrom(JsonReader.of(filed, context: _context).intOrNull('revision'));
  }

  static Day? _day(JsonReader r, String key) => Day.tryParse(r.stringOrNull(key));

  static ScheduleTask _task(JsonReader r) => ScheduleTask(
    id: r.string('id'),
    title: r.string('title'),
    days: r.intOrNull('days') ?? 0,
    phase: r.stringOr('phase'),
    notBefore: _day(r, 'not_before'),
    promised: _day(r, 'promised'),
    done: switch ((_day(r, 'done_from'), _day(r, 'done_to'))) {
      (final from?, final to?) => DayRange(from, to),
      _ => null,
    },
    revision: r.intOrNull('revision'),
  );

  static TaskLink _link(JsonReader r) {
    final wire = r.string('kind');
    return TaskLink(
      r.string('from'),
      r.string('to'),
      kind: _kinds[wire] ?? (throw FormatException('$_context: unknown link kind', wire)),
      lag: r.intOrNull('lag') ?? 0,
    );
  }
}
