// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'board.dart';
import 'controller.dart';
import 'notice.dart';
import 'plan_bars.dart';
import 'plan_list.dart';
import 'plan_painter.dart';
import 'schedule_board.dart';
import 'words.dart';

/// A day that counts for a project and is no task of its plan, with what it is called.
@immutable
class PlanMark {
  const PlanMark(this.day, this.title);

  final Day day;
  final String title;
}

/// A project on its days: a bar for each task, a diamond for each milestone, what waits for what, and the path that decides
/// the end. A change is planned while it is still in the hand, so the person sees what follows from it, and where the end
/// goes, before letting go.
///
/// A bar is carried along its row to another day, pulled at an end to take longer, and carried onto the row of another
/// task to wait for that one.
///
/// ```dart
/// PlanChart<Task>(
///   controller: controller,
///   draft: draft,
///   rows: [for (final t in tasks) BoardResource(id: t.id, title: t.title, group: t.phase)],
///   itemOf: (id, placement) => BoardItem(id: id, title: byId[id]!.title, placement: placement, data: byId[id]!, acts: may),
///   editing: BoardEditing(apply: save, rules: [withinRights, noCircle(() => draft)]),
/// )
/// ```
class PlanChart<T> extends StatefulWidget {
  const PlanChart({
    required this.controller,
    required this.draft,
    required this.rows,
    required this.itemOf,
    this.deadline,
    this.promised = const {},
    this.marks = const [],
    this.editing,
    this.onOpen,
    super.key,
  });

  /// How close it is, and whether it is drawn or, as [BoardForm.list], told in words.
  final BoardController controller;
  final PlanDraft draft;

  /// The tasks in their order, each group under its heading; their ids are those of the [draft].
  final List<BoardResource> rows;

  /// The item for a task on the days the plan gives it.
  final BoardItem<T> Function(String id, Placement placement) itemOf;

  /// The last day it may end, or null.
  final Day? deadline;

  /// The day a milestone was first promised for, drawn hollow where that is no longer its day.
  final Map<String, Day> promised;

  /// Days that count for the project but are no task of it: drawn over their day, moved by no plan.
  final List<PlanMark> marks;

  /// Its [BoardEditing.apply] asks [PlanDraft.editFor] what a change is to save. Null for a plan that is only read.
  final BoardEditing<T>? editing;
  final void Function(BoardItem<T> item)? onOpen;

  @override
  State<PlanChart<T>> createState() => _PlanChartState<T>();
}

class _PlanChartState<T> extends State<PlanChart<T>> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tellFacts();
  }

  @override
  void didUpdateWidget(PlanChart<T> old) {
    super.didUpdateWidget(old);
    _tellFacts();
    // another draft is other data: it knows every change that came back
    if (!identical(old.draft, widget.draft)) widget.editing?.session.settle(const []);
  }

  void _tellFacts() {
    final zone = BoardScope.zoneOf(context);
    widget.editing?.session.facts = () =>
        BoardFacts(items: const [], hours: OpenHours.always, zone: zone, now: BoardScope.nowOf(context));
  }

  /// The draft after all the person did to it, also what is still in the hand, where that can be.
  PlanDraft _changed(BoardZone zone) {
    final session = widget.editing?.session;
    return [
      ...?session?.pending,
      if (session != null && session.verdict.allows) ?session.inHand,
    ].fold(widget.draft, (draft, change) => draft.changed(change, zone));
  }

  /// The plan of [draft]; when tasks wait for one another in a circle, the plan without any link, and the circle.
  static (Plan, List<String>) _solve(PlanDraft draft) => switch (draft.calculate()) {
    final Plan plan => (plan, const []),
    PlanLoop(:final loop) => (
      PlanDraft(start: draft.start, tasks: draft.tasks, worksOn: draft.worksOn).calculate() as Plan,
      loop,
    ),
  };

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: editKeys(widget.editing?.session),
    child: FocusTraversalGroup(
      child: ListenableBuilder(
        listenable: Listenable.merge([widget.controller, widget.editing, widget.editing?.carried]),
        builder: (context, _) => _build(context),
      ),
    ),
  );

  Widget _build(BuildContext context) {
    final words = BoardScope.wordsOf(context), zone = BoardScope.zoneOf(context);
    final draft = _changed(zone);
    final (before, _) = _solve(widget.draft);
    final (plan, circle) = _solve(draft);
    final titles = {for (final row in widget.rows) row.id: row.title};
    String named(Iterable<String> ids) => ids.map((id) => titles[id] ?? '').join(', ');

    String tells(BoardChange<T> change) => switch (widget.draft.editFor(change, zone)) {
      TaskLinked(:final link, added: true) => words.startsAfter(named([link.from])),
      TaskPut(:final task) => words.range(DayRange(plan.tasks[task.id]!.start, plan.tasks[task.id]!.finish)),
      _ => words.told(ChangeKind.remove, ''),
    };
    final board = Board<T>(
      controller: widget.controller,
      items: [
        for (final row in widget.rows)
          if (plan.tasks[row.id] case final task?) widget.itemOf(row.id, task.placement(zone)),
      ],
      resources: widget.rows,
      options: const BoardOptions(),
      hours: OpenHours.always,
      editing: widget.editing,
      onOpen: widget.onOpen,
      note: (item) {
        final task = plan.tasks[item.id]!, after = draft.links.where((l) => l.to == item.id).map((l) => l.from);
        return [
          if (after.isNotEmpty) words.startsAfter(named(after)),
          if (task.done) words.done else if (task.critical) words.critical else words.slack(task.slack),
        ].join(', ');
      },
      tells: tells,
    );
    final sight = PlanSight(
      draft: draft,
      plan: plan,
      range: _range(before),
      deadline: widget.deadline,
      promised: widget.promised,
      marks: widget.marks,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Outcome<T>(
          controller: widget.controller,
          editing: widget.editing,
          text: circle.isEmpty ? _outcome(words, plan, before) : words.circle(named(circle)),
          alarm: circle.isNotEmpty || _behind(plan),
        ),
        Expanded(
          child: widget.controller.form == BoardForm.list
              ? PlanList<T>(board: board, sight: sight)
              : PlanBars<T>(board: board, sight: sight),
        ),
        if (widget.controller.form != BoardForm.list) PlanLegend(sight: sight),
        if (widget.editing case final editing?) BoardNotice<T>(editing: editing, tells: tells),
      ],
    );
  }

  bool _behind(Plan plan) => switch ((plan.finish, widget.deadline)) {
    (final finish?, final deadline?) => finish > deadline,
    _ => false,
  };

  String _outcome(BoardWords words, Plan plan, Plan before) {
    final finish = plan.finish, was = before.finish, deadline = widget.deadline;
    if (finish == null || was == null) return words.nothing;
    return [
      words.ends(finish),
      if (finish != was) words.endMoves(finish.since(was)),
      if (deadline != null) words.toDeadline(deadline.since(finish)),
    ].join(', ');
  }

  /// Whole weeks from the first day of the project to its last, with room behind to carry a task to. It is that of the plan
  /// as it was before the hand, so nothing slips away under it.
  DayRange _range(Plan plan) {
    final days = [
      widget.draft.start,
      ?widget.deadline,
      ...widget.promised.values,
      for (final mark in widget.marks) mark.day,
      for (final task in plan.tasks.values) ...[task.start, task.finish],
    ];
    final first = days.reduce((a, b) => b < a ? b : a), last = days.reduce((a, b) => b > a ? b : a);
    final start = first.startOfWeek(widget.controller.firstWeekday);
    final end = (last + 7 + last.since(first) ~/ 10).startOfWeek(widget.controller.firstWeekday) + 6;
    return DayRange(start, end);
  }
}

/// The answer the chart is looked at for, when the project ends, and the buttons.
class _Outcome<T> extends StatelessWidget {
  const _Outcome({required this.controller, required this.editing, required this.text, required this.alarm});

  final BoardController controller;
  final BoardEditing<T>? editing;
  final String text;
  final bool alarm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), words = BoardScope.wordsOf(context), session = editing?.session;
    final list = controller.form == BoardForm.list;
    Widget button(IconData sign, String name, VoidCallback? onPressed) =>
        IconButton(tooltip: name, onPressed: onPressed, icon: Icon(sign));
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            liveRegion: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (alarm) ...[
                  Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                ],
                Flexible(child: Text(text, style: theme.textTheme.titleMedium)),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (session != null) ...[
                button(Icons.undo_rounded, words.undo, session.undoes == null ? null : session.undo),
                button(Icons.redo_rounded, words.redo, session.canRedo ? session.redo : null),
              ],
              if (!list) ...[
                button(Icons.zoom_out_rounded, words.zoomOut, () => controller.zoom /= 1.25),
                button(Icons.zoom_in_rounded, words.zoomIn, () => controller.zoom *= 1.25),
              ],
              button(
                list ? Icons.view_timeline_outlined : Icons.view_agenda_outlined,
                list ? words.chart : words.form(BoardForm.list),
                () => controller.form = list ? BoardForm.resources : BoardForm.list,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
