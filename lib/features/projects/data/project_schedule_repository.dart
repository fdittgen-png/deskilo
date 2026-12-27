// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The schedule of a project through its one server door, `project_schedule_v1(w, op, data)`.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:schedule_board_core/schedule_board_core.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/project_schedule.dart';
import 'project_command.dart';
import 'project_milestone_repository.dart' show projectMilestoneDayOf;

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

  /// The schedule of [project] of [workspace], read strictly.
  Future<ProjectSchedule> read(String workspace, String project) async {
    final r = JsonReader.of(await _run(workspace, 'read', {'project': project}), context: _context);
    final links = r.objects('links', _link);
    return ProjectSchedule(
      title: r.string('title'),
      starts: _day(r, 'starts')!,
      ends: _day(r, 'ends'),
      tasks: r.objects('tasks', _task),
      links: links.nonNulls.toList(),
      linksUnread: links.contains(null),
      milestones: r.raw('milestones') == null ? const [] : r.objects('milestones', projectMilestoneDayOf),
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
      // a link belongs to two tasks: the server takes out only one that was read here, never another person's new one
      'links_before': [...?change.before?.links.map(_linkRow)],
      'links': [...after.links.map(_linkRow)],
    });
    return change.backFrom(JsonReader.of(filed, context: _context).intOrNull('revision'));
  }

  /// [link] as the door takes it.
  static ProjectRow _linkRow(TaskLink link) => {
    'from': link.from,
    'to': link.to,
    'kind': _wires[link.kind],
    'lag': link.lag,
  };

  /// The day under [key], or null.
  static Day? _day(JsonReader r, String key) => Day.tryParse(r.stringOrNull(key));

  /// One task as the door answers it.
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

  /// One link as the door answers it; null for one of a kind this app does not know, which [ProjectSchedule.linksUnread]
  /// tells of.
  static TaskLink? _link(JsonReader r) {
    final wire = r.string('kind'), kind = _kinds[wire];
    if (kind == null) {
      TraceLogger.instance.warn('projects', 'unknown kind of link on the wire: $wire');
      return null;
    }
    return TaskLink(r.string('from'), r.string('to'), kind: kind, lag: r.intOrNull('lag') ?? 0);
  }
}
