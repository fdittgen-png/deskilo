// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The schedule of a project as its people made it: the tasks, what each waits for, and the days a finished one really took.
// The days of every task, the end and the critical path are never kept: the plan calculates them (schedule_board_core).
import 'package:schedule_board_core/schedule_board_core.dart';

import 'project_milestone_day.dart';

/// One task. Without days of work it is a milestone.
class ScheduleTask {
  const ScheduleTask({
    required this.id,
    required this.title,
    required this.days,
    this.phase = '',
    this.notBefore,
    this.promised,
    this.done,
    this.revision,
  });

  final String id;
  final String title;

  /// The heading it stands under; empty for none.
  final String phase;

  /// The working days it takes.
  final int days;

  /// The day it is wished for: it starts then, or later when what it waits for ends later.
  final Day? notBefore;

  /// The day a milestone was promised for.
  final Day? promised;

  /// The days a finished task really took.
  final DayRange? done;

  /// The state it was read in; null while the server does not have it.
  final int? revision;

  /// Whether it is a day to reach, without work of its own.
  bool get isMilestone => days == 0;

  /// It as the plan calculates with it.
  PlanTask get planned => PlanTask(id: id, days: days, notBefore: notBefore, actual: done);

  /// It with the days a change on the chart gave it.
  ScheduleTask replanned(PlanTask task) => _with(days: task.days, notBefore: task.notBefore, revision: revision);

  /// It as the server filed it at [revision]; null once the server no longer has it.
  ScheduleTask at(int? revision) => _with(days: days, notBefore: notBefore, revision: revision);

  /// It with other days and another state.
  ScheduleTask _with({required int days, required Day? notBefore, required int? revision}) => ScheduleTask(
    id: id,
    title: title,
    days: days,
    phase: phase,
    notBefore: notBefore,
    promised: promised,
    done: done,
    revision: revision,
  );
}

/// A task with every link that starts or ends at it: what one change files whole.
typedef TaskWithLinks = ({ScheduleTask task, List<TaskLink> links});

/// One change of a schedule: a task from what it was read as to what it is to be. No [before] is a new task, no [after] one
/// taken out.
class ScheduleChange {
  const ScheduleChange({required this.before, required this.after});

  final TaskWithLinks? before;
  final TaskWithLinks? after;

  /// The change that takes this one back, once it was filed at [revision] (null when the task was taken out). What it leads
  /// back to keeps the revision it was read with, by which [ScheduleWays] knows it again.
  ScheduleChange backFrom(int? revision) => ScheduleChange(before: _at(after, revision), after: before);

  /// This change made on [revision] of its task.
  ScheduleChange on(int? revision) => ScheduleChange(before: _at(before, revision), after: after);

  /// [part] with its task at [revision]; null when there is none.
  static TaskWithLinks? _at(TaskWithLinks? part, int? revision) =>
      part == null ? null : (task: part.task.at(revision), links: part.links);
}

/// Under which revision each task stands again that Undo or Redo brought back. The server counts on with every change, so a
/// task taken back is as it was under a new number, and an older step back still names the one before.
class ScheduleWays {
  /// The revision a task has now, by the task and the revision under which it was the same.
  final _now = <(String, int), int>{};

  /// [way], a step back or forth, on the revision its task has now. It stays as it is when the task was not brought back
  /// since: if somebody else changed it, the server refuses the step.
  ScheduleChange current(ScheduleChange way) {
    final task = way.before?.task;
    if (task == null) return way;
    var revision = task.revision;
    for (var next = revision; next != null; next = _now[(task.id, next)]) {
      revision = next;
    }
    return way.on(revision);
  }

  /// Remembers that [change] was filed; [back] is what takes it back. Only a [step] back or forth brought the task back as it
  /// was once.
  void filed(ScheduleChange change, ScheduleChange back, {required bool step}) {
    final was = change.after?.task, now = back.before?.task.revision;
    if (was == null || now == null) return;
    // a task that was taken out begins at 1 again: that number is the newest now, whatever it stood for before
    _now.remove((was.id, now));
    final before = was.revision;
    if (step && before != null && before != now) _now[(was.id, before)] = now;
  }
}

/// The plan of one project as it was read.
class ProjectSchedule {
  const ProjectSchedule({
    required this.title,
    required this.starts,
    required this.ends,
    required this.tasks,
    required this.links,
    this.linksUnread = false,
    this.milestones = const [],
  });

  /// The project's.
  final String title;
  final Day starts;

  /// Its last day; null while it is open-ended.
  final Day? ends;

  /// In the order they were made.
  final List<ScheduleTask> tasks;
  final List<TaskLink> links;

  /// Whether the server holds links of a kind this app does not know. They are not among [links], so the plan does not
  /// count them and no change made here touches them.
  final bool linksUnread;

  /// The milestones of the project, which the plan marks on their day and does not calculate with.
  final List<ProjectMilestoneDay> milestones;

  /// The task [id], or null.
  ScheduleTask? task(String id) => tasks.where((task) => task.id == id).firstOrNull;

  /// The tasks with those of a phase together, in the order of its first one; those of no phase come first.
  List<ScheduleTask> get byPhase {
    final phases = {'', for (final task in tasks) task.phase};
    return [for (final phase in phases) ...tasks.where((task) => task.phase == phase)];
  }

  /// The task [id] with its links; null when the schedule does not have it.
  TaskWithLinks? withLinks(String id) => switch (task(id)) {
    final task? => (task: task, links: links.where((link) => link.from == id || link.to == id).toList()),
    null => null,
  };

  /// It as the plan calculates with it, over the days work is done on.
  PlanDraft draft(bool Function(Day day) worksOn) =>
      PlanDraft(start: starts, tasks: [for (final task in tasks) task.planned], links: links, worksOn: worksOn);

  /// What [edit], made on the chart, changes; null when its task is gone meanwhile.
  ScheduleChange? changeOf(PlanEdit edit) {
    final before = withLinks(switch (edit) {
      TaskPut(:final task) => task.id,
      TaskLinked(:final link) => link.to,
      TaskGone(:final id) => id,
    });
    if (before == null) return null;
    return ScheduleChange(
      before: before,
      after: switch (edit) {
        TaskPut(:final task) => (task: before.task.replanned(task), links: before.links),
        TaskLinked(:final link, :final added) => (
          task: before.task,
          links: [...before.links.where((l) => l.from != link.from || l.to != link.to), if (added) link],
        ),
        TaskGone() => null,
      },
    );
  }
}
