// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:math' as math;

import 'change.dart';
import 'day.dart';
import 'item.dart';
import 'zone.dart';

/// What of the first task the second one waits for.
enum LinkKind { finishToStart, startToStart, finishToFinish, startToFinish }

/// [to] waits for [from], and [lag] working days more; a negative lag lets the two overlap.
final class TaskLink {
  const TaskLink(this.from, this.to, {this.kind = LinkKind.finishToStart, this.lag = 0});

  final String from;
  final String to;
  final LinkKind kind;
  final int lag;
}

/// A task as the person plans it.
final class PlanTask {
  const PlanTask({required this.id, required this.days, this.notBefore, this.actual}) : assert(days >= 0, 'no days');

  final String id;

  /// The working days it takes; 0 is a milestone.
  final int days;

  /// The day the person wishes for: it starts then, or later when what it waits for ends later. For a milestone, the day
  /// it is due.
  final Day? notBefore;

  /// The days a finished task really took: it stays there, whatever the links say.
  final DayRange? actual;
}

/// A task with the days the calculation gives it.
final class PlannedTask {
  const PlannedTask({
    required this.id,
    required this.start,
    required this.finish,
    required this.latest,
    required this.slack,
    required this.critical,
    required this.done,
  });

  final String id;
  final Day start;

  /// Its last day, included. A milestone's is its [start].
  final Day finish;

  /// The last day it may end without the end of the project slipping.
  final Day latest;

  /// The working days from [finish] to [latest].
  final int slack;

  /// Whether a day lost here is a day lost for the project.
  final bool critical;
  final bool done;

  /// Where it stands on a board, in a row of its own.
  Placement placement(BoardZone zone) =>
      Placement(start: zone.instantOf(start, 0), end: zone.instantOf(finish + 1, 0), resourceId: id, allDay: true);
}

sealed class PlanResult {
  const PlanResult();
}

/// The tasks wait for one another in a circle: [loop] names them in order, each waiting for the one before it.
final class PlanLoop extends PlanResult {
  const PlanLoop(this.loop);

  final List<String> loop;
}

final class Plan extends PlanResult {
  const Plan({required this.tasks, required this.criticalPath, required this.criticalLinks, required this.finish});

  final Map<String, PlannedTask> tasks;

  /// The unfinished tasks that decide the end, in the order of their days.
  final List<String> criticalPath;

  /// The links along which a delay travels to the end.
  final Set<TaskLink> criticalLinks;

  /// The last day of the project, or null without a task.
  final Day? finish;
}

/// What a change made by hand on a project chart asks for, for the host to save.
sealed class PlanEdit {
  const PlanEdit();
}

/// [task] begins on another day at the earliest, or takes another number of days.
final class TaskPut extends PlanEdit {
  const TaskPut(this.task);

  final PlanTask task;
}

/// A task waits for another one from now on, or no longer when not [added].
final class TaskLinked extends PlanEdit {
  const TaskLinked(this.link, {required this.added});

  final TaskLink link;
  final bool added;
}

final class TaskGone extends PlanEdit {
  const TaskGone(this.id);

  final String id;
}

/// A project as its people plan it: its first day, its tasks and what they wait for. Only this is saved; the days of every
/// task, the end and the critical path come out of [calculate], so they never contradict it.
final class PlanDraft {
  const PlanDraft({required this.start, required this.tasks, this.links = const [], this.worksOn = _always});

  final Day start;
  final List<PlanTask> tasks;
  final List<TaskLink> links;

  /// Whether work is done on a day; tasks are counted in these days only.
  final bool Function(Day day) worksOn;

  static bool _always(Day day) => true;

  /// The days of every task, the end, and the path that decides it. Whether a deadline is kept is one look at the end; it
  /// changes neither the path nor the slack.
  PlanResult calculate() => _calculate(this);

  /// Whether [added] would make a task wait for itself, so it can be refused before it is saved.
  bool closesLoop(TaskLink added) {
    final open = [added.to], seen = <String>{};
    while (open.isNotEmpty) {
      final id = open.removeLast();
      if (id == added.from) return true;
      if (seen.add(id)) open.addAll(links.where((l) => l.from == id).map((l) => l.to));
    }
    return false;
  }

  /// This draft after [change]; the same when its task is not there, or not yet there again.
  PlanDraft changed<T>(BoardChange<T> change, BoardZone zone) =>
      tasks.any((task) => task.id == change.item?.id) ? after(editFor(change, zone)) : this;

  /// What [change] asks for, made on a task of this draft. The rows of a project chart are its tasks, so a task carried
  /// along its row begins on another day, one pulled at an end takes longer or less, and one carried onto the row of
  /// another waits for that one. One that was put back stands as this draft has it.
  PlanEdit editFor<T>(BoardChange<T> change, BoardZone zone) {
    final id = change.item!.id, after = change.after;
    if (after == null) return TaskGone(id);
    final before = change.before ?? after;
    if (after.resourceId != id) return TaskLinked(TaskLink(after.resourceId!, id), added: true);
    if (before.resourceId != id) return TaskLinked(TaskLink(before.resourceId!, id), added: false);
    final task = tasks.firstWhere((task) => task.id == id);
    final from = daysOf(before.start, before.end, zone), to = daysOf(after.start, after.end, zone);
    return TaskPut(
      PlanTask(
        id: id,
        days: from.length == to.length ? task.days : math.max(1, to.days.where(worksOn).length),
        notBefore: from.first == to.first ? task.notBefore : to.first,
        actual: task.actual,
      ),
    );
  }

  /// This draft after [edit].
  PlanDraft after(PlanEdit edit) => switch (edit) {
    TaskPut(:final task) => _with(tasks: [for (final t in tasks) t.id == task.id ? task : t]),
    TaskGone(:final id) => _with(tasks: tasks.where((task) => task.id != id).toList()),
    TaskLinked(:final link, :final added) => _with(
      links: [...links.where((l) => l.from != link.from || l.to != link.to), if (added) link],
    ),
  };

  PlanDraft _with({List<PlanTask>? tasks, List<TaskLink>? links}) =>
      PlanDraft(start: start, tasks: tasks ?? this.tasks, links: links ?? this.links, worksOn: worksOn);
}

/// No task may come to wait for itself.
BoardRule<T> noCircle<T>(PlanDraft Function() draft) =>
    (change, facts) => switch (draft().editFor(change, facts.zone)) {
      TaskLinked(:final link, added: true) when draft().closesLoop(link) => const Blocks(BoardIssue.circle),
      _ => const Fits(),
    };

/// The critical path method: forwards for the first possible days, backwards for the last ones. Links to tasks that are not
/// there are ignored.
PlanResult _calculate(PlanDraft draft) {
  final PlanDraft(:tasks, :links, :start, :worksOn) = draft;
  final byId = {for (final task in tasks) task.id: task};
  final known = [
    for (final l in links)
      if (byId.containsKey(l.from) && byId.containsKey(l.to)) l,
  ];
  final into = <String, List<TaskLink>>{}, outOf = <String, List<TaskLink>>{};
  for (final link in known) {
    (into[link.to] ??= []).add(link);
    (outOf[link.from] ??= []).add(link);
  }

  final order = _inOrder(tasks, into, outOf);
  if (order.length < tasks.length) return PlanLoop(_loopAmong({...byId.keys}..removeAll(order), into));

  final axis = _WorkAxis(start, worksOn), inOrder = [for (final id in order) byId[id]!];
  final (:from, :to) = _forwards(inOrder, into, axis);
  final latest = _backwards(inOrder, outOf, byId, end: to.values.fold(0, math.max));
  final planned = {
    for (final id in order)
      id: PlannedTask(
        id: id,
        start: axis.dayOf(from[id]!, milestone: to[id] == from[id]),
        finish: axis.dayOf(math.max(from[id]!, to[id]! - 1), milestone: to[id] == from[id]),
        latest: axis.dayOf(math.max(0, latest[id]! - 1), milestone: false),
        slack: latest[id]! - to[id]!,
        critical: byId[id]!.actual == null && latest[id] == to[id],
        done: byId[id]!.actual != null,
      ),
  };
  bool critical(String id) => planned[id]!.critical;
  return Plan(
    tasks: planned,
    criticalPath: order.where(critical).toList()..sort((a, b) => from[a]!.compareTo(from[b]!)),
    criticalLinks: {
      for (final l in known)
        if (critical(l.from) &&
            critical(l.to) &&
            _earliest(l, from[l.from]!, to[l.from]!, byId[l.to]!.days) == from[l.to])
          l,
    },
    finish: planned.values.map((t) => t.finish).fold<Day?>(null, (a, b) => a == null || b > a ? b : a),
  );
}

/// The first day-counts at which each task of [order] may begin and end.
({Map<String, int> from, Map<String, int> to}) _forwards(
  List<PlanTask> order,
  Map<String, List<TaskLink>> into,
  _WorkAxis axis,
) {
  final from = <String, int>{}, to = <String, int>{};
  for (final PlanTask(:id, :days, :actual, notBefore: wish) in order) {
    if (actual != null) {
      from[id] = axis.before(actual.first);
      to[id] = math.max(from[id]!, axis.before(actual.last + 1));
      continue;
    }
    var begin = wish == null ? 0 : axis.before(days == 0 ? wish + 1 : wish);
    for (final link in into[id] ?? const <TaskLink>[]) {
      begin = math.max(begin, _earliest(link, from[link.from]!, to[link.from]!, days));
    }
    from[id] = begin;
    to[id] = begin + days;
  }
  return (from: from, to: to);
}

/// The last day-count at which each task of [order] may end without moving the [end] of the plan.
Map<String, int> _backwards(
  List<PlanTask> order,
  Map<String, List<TaskLink>> outOf,
  Map<String, PlanTask> byId, {
  required int end,
}) {
  final latest = <String, int>{};
  for (final task in order.reversed) {
    var last = end;
    for (final link in outOf[task.id] ?? const <TaskLink>[]) {
      final next = byId[link.to]!;
      if (next.actual == null) last = math.min(last, _latest(link, latest[next.id]!, next.days, task.days));
    }
    latest[task.id] = last;
  }
  return latest;
}

/// The first day-count at which the second task may begin.
int _earliest(TaskLink link, int from, int to, int days) => switch (link.kind) {
  LinkKind.finishToStart => to + link.lag,
  LinkKind.startToStart => from + link.lag,
  LinkKind.finishToFinish => to + link.lag - days,
  LinkKind.startToFinish => from + link.lag - days,
};

/// The last day-count at which the first task may end, when the second ends at [latest].
int _latest(TaskLink link, int latest, int secondDays, int firstDays) => switch (link.kind) {
  LinkKind.finishToStart => latest - secondDays - link.lag,
  LinkKind.startToStart => latest - secondDays - link.lag + firstDays,
  LinkKind.finishToFinish => latest - link.lag,
  LinkKind.startToFinish => latest - link.lag + firstDays,
};

/// The ids so that each comes after all it waits for; shorter than [tasks] when some wait in a circle.
List<String> _inOrder(List<PlanTask> tasks, Map<String, List<TaskLink>> into, Map<String, List<TaskLink>> outOf) {
  final waits = {for (final task in tasks) task.id: into[task.id]?.length ?? 0};
  final order = [
    for (final task in tasks)
      if (waits[task.id] == 0) task.id,
  ];
  for (var i = 0; i < order.length; i++) {
    for (final link in outOf[order[i]] ?? const <TaskLink>[]) {
      if ((waits[link.to] = waits[link.to]! - 1) == 0) order.add(link.to);
    }
  }
  return order;
}

/// One circle among [stuck]: walked back from any of them, for each still waits for another one of them.
List<String> _loopAmong(Set<String> stuck, Map<String, List<TaskLink>> into) {
  final path = <String>[stuck.first];
  while (true) {
    final before = into[path.last]!.firstWhere((l) => stuck.contains(l.from)).from;
    final seen = path.indexOf(before);
    if (seen >= 0) return path.sublist(seen).reversed.toList();
    path.add(before);
  }
}

/// The working days from the start of the project, numbered from 0. A year without a working day counts every day.
final class _WorkAxis {
  _WorkAxis(this._start, bool Function(Day) worksOn)
    : _worksOn = Iterable.generate(366, (i) => _start + i).any(worksOn) ? worksOn : _always;

  static bool _always(Day day) => true;

  final Day _start;
  final bool Function(Day) _worksOn;
  final _days = <Day>[];
  late Day _next = _start;

  /// How many working days lie between the start and [day].
  int before(Day day) {
    while (_next < day) {
      _step();
    }
    final i = _days.indexWhere((d) => d >= day);
    return i < 0 ? _days.length : i;
  }

  /// The day numbered [index]. A milestone stands at the end of the day before, where the work it closes ended.
  Day dayOf(int index, {required bool milestone}) {
    final i = milestone ? math.max(0, index - 1) : math.max(0, index);
    while (_days.length <= i) {
      _step();
    }
    return _days[i];
  }

  void _step() {
    if (_worksOn(_next)) _days.add(_next);
    _next = _next + 1;
  }
}
