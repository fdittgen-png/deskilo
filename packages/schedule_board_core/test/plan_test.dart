// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dates of a project come out of its tasks and of what waits for what, in working days; finished work stays where
// it was, and a circle is named instead of calculated.
import 'package:schedule_board_core/schedule_board_core.dart';
import 'package:test/test.dart';

void main() {
  final monday = Day.of(2026, 2, 2);
  bool weekdays(Day day) => day.weekday <= 5;
  Plan plan(List<PlanTask> tasks, List<TaskLink> links) =>
      PlanDraft(start: monday, tasks: tasks, links: links, worksOn: weekdays).calculate() as Plan;
  String days(Plan plan, String id) =>
      '${plan.tasks[id]!.start.iso}..${plan.tasks[id]!.finish.iso}'.replaceAll('2026-', '');

  test('a task starts when the last one it waits for has ended, over the weekend', () {
    final p = plan(
      const [
        PlanTask(id: 'survey', days: 3),
        PlanTask(id: 'permit', days: 5),
        PlanTask(id: 'build', days: 4),
        PlanTask(id: 'handover', days: 0),
      ],
      const [TaskLink('survey', 'build'), TaskLink('permit', 'build'), TaskLink('build', 'handover')],
    );
    expect(days(p, 'survey'), '02-02..02-04');
    expect(days(p, 'permit'), '02-02..02-06');
    expect(days(p, 'build'), '02-09..02-12');
    expect(days(p, 'handover'), '02-12..02-12', reason: 'a milestone stands on the day the work it closes ends');
    expect(p.finish!.iso, '2026-02-12');
    expect(p.criticalPath, ['permit', 'build', 'handover']);
    expect([for (final link in p.criticalLinks) '${link.from}>${link.to}'], ['permit>build', 'build>handover']);
    expect({for (final t in p.tasks.values) t.id: t.slack}, {'survey': 2, 'permit': 0, 'build': 0, 'handover': 0});
    expect(p.tasks['survey']!.latest.iso, '2026-02-06');
  });

  test('the four kinds of link, with a lag and an overlap', () {
    String second(LinkKind kind, int lag) => days(
      plan(const [PlanTask(id: 'a', days: 4), PlanTask(id: 'b', days: 2)], [TaskLink('a', 'b', kind: kind, lag: lag)]),
      'b',
    );
    expect(second(LinkKind.finishToStart, 0), '02-06..02-09');
    expect(second(LinkKind.finishToStart, 1), '02-09..02-10');
    expect(second(LinkKind.finishToStart, -2), '02-04..02-05');
    expect(second(LinkKind.startToStart, 1), '02-03..02-04');
    expect(second(LinkKind.finishToFinish, 0), '02-04..02-05');
    expect(second(LinkKind.startToFinish, 0), '02-02..02-03', reason: 'nothing starts before the project');
  });

  test('a wish holds until something before it takes longer', () {
    Plan wish(int daysBefore) => plan(
      [
        PlanTask(id: 'a', days: daysBefore),
        PlanTask(id: 'b', days: 1, notBefore: Day.of(2026, 2, 7)),
        PlanTask(id: 'due', days: 0, notBefore: Day.of(2026, 2, 13)),
      ],
      const [TaskLink('a', 'b')],
    );
    expect(days(wish(2), 'b'), '02-09..02-09', reason: 'a Saturday wish is the Monday after');
    expect(days(wish(7), 'b'), '02-11..02-11');
    expect(days(wish(2), 'due'), '02-13..02-13');
  });

  test('finished work stays where it was and is on no critical path', () {
    final p = plan(
      [
        PlanTask(id: 'a', days: 2, actual: DayRange(Day.of(2026, 2, 2), Day.of(2026, 2, 6))),
        const PlanTask(id: 'b', days: 2),
      ],
      const [TaskLink('a', 'b')],
    );
    expect((days(p, 'a'), days(p, 'b')), ('02-02..02-06', '02-09..02-10'));
    expect(p.tasks['a']!.done, isTrue);
    expect(p.criticalPath, ['b']);
    expect(p.criticalLinks, isEmpty);
  });

  test('a circle is named in the order of waiting, and can be refused before it is made', () {
    const tasks = [
      PlanTask(id: 'x', days: 1),
      PlanTask(id: 'a', days: 1),
      PlanTask(id: 'b', days: 1),
      PlanTask(id: 'c', days: 1),
      PlanTask(id: 'after', days: 1),
    ];
    const links = [TaskLink('x', 'a'), TaskLink('a', 'b'), TaskLink('b', 'c'), TaskLink('c', 'after')];
    final draft = PlanDraft(start: monday, tasks: tasks, links: links);
    expect(draft.closesLoop(const TaskLink('c', 'a')), isTrue);
    expect(draft.closesLoop(const TaskLink('a', 'a')), isTrue);
    expect(draft.closesLoop(const TaskLink('x', 'c')), isFalse);
    final result = draft.after(const TaskLinked(TaskLink('c', 'a'), added: true)).calculate();
    final loop = (result as PlanLoop).loop;
    expect(loop.toSet(), {'a', 'b', 'c'});
    expect(loop.indexOf('b'), (loop.indexOf('a') + 1) % 3);
  });

  test('nothing to plan, a link to nowhere and a year without a working day', () {
    expect(plan(const [], const []).finish, isNull);
    expect(days(plan(const [PlanTask(id: 'a', days: 1)], const [TaskLink('gone', 'a')]), 'a'), '02-02..02-02');
    final never = PlanDraft(
      start: monday,
      tasks: const [PlanTask(id: 'a', days: 2)],
      worksOn: (_) => false,
    );
    expect(days(never.calculate() as Plan, 'a'), '02-02..02-03');
  });

  group('by hand', () {
    const zone = UtcZone();
    Placement on(String row, int from, int to) => Placement(
      start: zone.instantOf(monday + from, 0),
      end: zone.instantOf(monday + to + 1, 0),
      resourceId: row,
      allDay: true,
    );
    BoardChange<void> change(String id, Placement before, Placement? after) =>
        BoardChange.of(BoardItem(id: id, title: id, placement: before, data: null), after);
    final draft = PlanDraft(
      start: monday,
      worksOn: weekdays,
      tasks: const [
        PlanTask(id: 'a', days: 3),
        PlanTask(id: 'b', days: 2),
      ],
    );

    test('a task carried along its row keeps its work; over a weekend it is still three days', () {
      final edit = draft.editFor(change('a', on('a', 0, 2), on('a', 4, 6)), zone);
      expect((edit as TaskPut).task.days, 3);
      expect(days(draft.after(edit).calculate() as Plan, 'a'), '02-06..02-10');
    });

    test('pulled at its end it takes the working days it was pulled over, and gets no wish it did not have', () {
      final edit = draft.editFor(change('a', on('a', 0, 2), on('a', 0, 7)), zone) as TaskPut;
      expect((edit.task.days, edit.task.notBefore), (6, null));
    });

    test('carried onto another row it waits for that task; taken back, it no longer does', () {
      final link = change('b', on('b', 0, 1), on('a', 0, 1));
      final linked = draft.after(draft.editFor(link, zone));
      expect(days(linked.calculate() as Plan, 'b'), '02-05..02-06');
      expect(linked.after(draft.editFor(link, zone)).links, hasLength(1), reason: 'said twice it is still one link');
      expect(linked.after(linked.editFor(link.inverse, zone)).links, isEmpty);

      final facts = BoardFacts<void>(items: const [], hours: OpenHours.always, zone: zone, now: DateTime.utc(2026));
      expect(judge(link, facts, [noCircle<void>(() => draft)]), isA<Fits>());
      final back = judge(change('a', on('a', 0, 2), on('b', 0, 2)), facts, [noCircle<void>(() => linked)]);
      expect((back as Blocks).issue, BoardIssue.circle);
    });

    test('a task that goes takes its links with it', () {
      final linked = draft.after(const TaskLinked(TaskLink('a', 'b'), added: true));
      final left = linked.after(linked.editFor(change('a', on('a', 0, 2), null), zone));
      expect(days(left.calculate() as Plan, 'b'), '02-02..02-03');
    });

    test('one put back where it stood is the task the draft has', () {
      final item = BoardItem<void>(id: 'a', title: 'a', placement: on('a', 0, 2), data: null);
      final edit = draft.editFor(BoardChange(item: item, after: item.placement), zone) as TaskPut;
      expect((edit.task.days, edit.task.notBefore), (3, null));
    });
  });

  test('five hundred tasks in a chain are planned at once', () {
    final watch = Stopwatch()..start();
    final p = plan(
      [for (var i = 0; i < 500; i++) PlanTask(id: '$i', days: 2)],
      [for (var i = 1; i < 500; i++) TaskLink('${i - 1}', '$i')],
    );
    expect(p.criticalPath, hasLength(500));
    expect(watch.elapsedMilliseconds, lessThan(500));
  });
}
