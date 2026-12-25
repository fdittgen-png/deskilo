// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A project's schedule without its page: what a change asks for, how it goes through the server's door, and that the change
// which takes one back says exactly what was there before.
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/data/project_schedule_repository.dart';
import 'package:deskilo/features/projects/domain/project_schedule.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

final _monday = Day.of(2026, 5, 18);

ScheduleTask _task(String id, {String phase = '', int days = 2, int? revision = 1}) =>
    ScheduleTask(id: id, title: 'Task $id', days: days, phase: phase, revision: revision);

final _schedule = ProjectSchedule(
  title: 'Website',
  starts: _monday,
  ends: null,
  tasks: [
    _task('a', phase: 'Design'),
    _task('b', phase: 'Making'),
    _task('c', phase: 'Design'),
    _task('d'),
  ],
  links: const [TaskLink('a', 'b'), TaskLink('b', 'd')],
);

void main() {
  test('the tasks of a phase stand together, those of none first', () {
    expect([for (final task in _schedule.byPhase) task.id], ['d', 'a', 'c', 'b']);
  });

  test('a bar put elsewhere keeps the title, the phase and the links of its task', () {
    final change = _schedule.changeOf(TaskPut(PlanTask(id: 'b', days: 4, notBefore: _monday + 7)))!;
    final after = change.after!;
    expect(
      (after.task.title, after.task.phase, after.task.days, after.task.notBefore),
      ('Task b', 'Making', 4, _monday + 7),
    );
    expect(after.links, change.before!.links);
    expect(after.links, hasLength(2), reason: 'what it waits for and what waits for it');
  });

  test('a new link belongs to the task that waits', () {
    final change = _schedule.changeOf(const TaskLinked(TaskLink('c', 'b'), added: true))!;
    expect(change.after!.task.id, 'b');
    expect([for (final link in change.after!.links) (link.from, link.to)], [('a', 'b'), ('b', 'd'), ('c', 'b')]);
  });

  test('a change of a task that is gone asks for nothing', () {
    expect(_schedule.changeOf(const TaskGone('x')), isNull);
  });

  group('through the door', () {
    late List<(String, ProjectRow)> sent;
    late ProjectRow answer;
    late ProjectScheduleRepository repository;

    setUp(() {
      sent = [];
      answer = const {};
      repository = ProjectScheduleRepository((w, op, data) async {
        sent.add((op, data));
        return answer;
      });
    });

    test('a schedule is read with its days, its links and what is done', () async {
      answer = {
        'title': 'Website',
        'starts': '2026-05-18',
        'ends': null,
        'tasks': [
          {
            'id': 'a',
            'title': 'Design',
            'phase': 'Making',
            'days': 3,
            'not_before': '2026-05-20',
            'promised': null,
            'done_from': '2026-05-20',
            'done_to': '2026-05-22',
            'revision': 4,
          },
        ],
        'links': [
          {'from': 'a', 'to': 'b', 'kind': 'start_start', 'lag': 2},
        ],
      };
      final read = await repository.read('ws', 'p');
      final task = read.tasks.single, link = read.links.single;
      expect((read.starts, read.ends), (_monday, null));
      expect(
        (task.days, task.notBefore, task.done, task.revision),
        (3, _monday + 2, DayRange(_monday + 2, _monday + 4), 4),
      );
      expect((link.kind, link.lag), (LinkKind.startToStart, 2));
    });

    test('a kind of link this app does not know is left out and told of', () async {
      answer = {
        'title': 'Website',
        'starts': '2026-05-18',
        'tasks': <ProjectRow>[],
        'links': [
          {'from': 'a', 'to': 'b', 'kind': 'someday'},
          {'from': 'b', 'to': 'c', 'kind': 'finish_start'},
        ],
      };
      final read = await repository.read('ws', 'p');
      expect((read.links.map((l) => l.kind).toList().toString(), read.linksUnread), ('[LinkKind.finishToStart]', true));
    });

    test('a changed task is sent whole over the state it was read in, and its way back over the new one', () async {
      answer = const {'revision': 2};
      final change = _schedule.changeOf(const TaskPut(PlanTask(id: 'b', days: 5)))!;
      final back = await repository.file('ws', 'p', change);
      final (op, data) = sent.single;
      expect(op, 'put');
      expect(
        (data['id'], data['title'], data['phase'], data['days'], data['revision']),
        ('b', 'Task b', 'Making', 5, 1),
      );
      expect(data['links'], hasLength(2));
      await repository.file('ws', 'p', back);
      expect((sent.last.$2['days'], sent.last.$2['revision']), (2, 2), reason: 'as it was, over what this left');
    });

    test('a change says which links it was made on, so that no other one goes; its way back says the same', () async {
      String pairs(String key) =>
          (sent.last.$2[key]! as List<ProjectRow>).map((link) => '${link['from']}>${link['to']}').join(' ');
      answer = const {'revision': 2};
      final back = await repository.file(
        'ws',
        'p',
        _schedule.changeOf(const TaskLinked(TaskLink('a', 'b'), added: false))!,
      );
      expect((pairs('links_before'), pairs('links')), ('a>b b>d', 'b>d'));
      await repository.file('ws', 'p', back);
      expect((pairs('links_before'), pairs('links')), ('b>d', 'a>b b>d'));

      await repository.file('ws', 'p', ScheduleChange(before: null, after: (task: _task('n'), links: const [])));
      expect(pairs('links_before'), isEmpty, reason: 'nobody had read a new task before');
    });

    test('a task taken out comes back as a new one with its links', () async {
      final back = await repository.file('ws', 'p', _schedule.changeOf(const TaskGone('b'))!);
      expect(sent.single.$1, 'remove');
      expect((sent.single.$2['id'], sent.single.$2['revision']), ('b', 1));
      await repository.file('ws', 'p', back);
      final (op, data) = sent.last;
      expect((op, data['id'], data['title'], data['revision']), ('put', 'b', 'Task b', null));
      expect(data['links'], hasLength(2));
    });

    test('a new task is taken back by removing it as it was filed', () async {
      answer = const {'revision': 1};
      final change = ScheduleChange(before: null, after: (task: _task('n', revision: null), links: const []));
      final back = await repository.file('ws', 'p', change);
      expect(sent.single.$2['revision'], isNull);
      await repository.file('ws', 'p', back);
      expect((sent.last.$1, sent.last.$2['id'], sent.last.$2['revision']), ('remove', 'n', 1));
    });
  });

  group('steps back over one task', () {
    /// A change of the task b from [from] days, read at [revision], to [to] days.
    ScheduleChange change(int from, int to, int revision) => ScheduleChange(
      before: (task: _task('b', days: from, revision: revision), links: const []),
      after: (task: _task('b', days: to, revision: revision), links: const []),
    );

    test('go on the revision under which the task stands again, back and forth', () {
      final ways = ScheduleWays();
      final first = change(2, 3, 1).backFrom(2), second = change(3, 4, 2).backFrom(3);
      // files [way] at [revision]; what it was made on, and what takes it back
      (int?, ScheduleChange) step(ScheduleChange way, int revision) {
        final now = ways.current(way), back = now.backFrom(revision);
        ways.filed(now, back, step: true);
        return (now.before?.task.revision, back);
      }

      final (onSecond, forthSecond) = step(second, 4);
      final (onFirst, forthFirst) = step(first, 5);
      expect((onSecond, onFirst), (3, 4));
      final (againFirst, _) = step(forthFirst, 6);
      final (againSecond, _) = step(forthSecond, 7);
      expect((againFirst, againSecond), (5, 6));
    });

    test('a number the task has again, after it was taken out, stands for what it is now', () {
      final ways = ScheduleWays();
      // the task was at 2, was changed to 3 and taken back at 4: what it was at 2 is 4 now
      final second = change(3, 4, 2).backFrom(3);
      ways.filed(second, second.backFrom(4), step: true);
      // taken out and brought back it begins at 1, and the next change is number 2 again
      final next = change(3, 5, 1);
      ways.filed(next, next.backFrom(2), step: false);
      expect(ways.current(next.backFrom(2)).before?.task.revision, 2);
    });

    test('a step over a task that was not brought back names the revision it knew', () {
      final first = change(2, 3, 1).backFrom(2);
      expect(ScheduleWays().current(first).before?.task.revision, 2, reason: 'the server refuses it');
    });
  });
}
