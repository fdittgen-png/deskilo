// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of a member's own time, what is read of it and what a save does when an answer was lost.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/projects/application/member_time_actions.dart';
import 'package:deskilo/features/projects/application/member_time_refusal.dart';
import 'package:deskilo/features/projects/data/member_time_repository.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/presentation/member_time_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

const _project = MemberProject(id: 'p-1', title: 'Fair', starts: '2026-03-01', ends: '2026-03-31');
const _today = '2026-03-10';

/// What is wrong with two hours on [_project], with what the case changes.
Map<MemberTimeField, MemberTimeProblem> _wrong({
  MemberProject? project = _project,
  String day = _today,
  bool hourExists = true,
  String? lastDay,
  String typed = '2 h',
  int? minutes = 120,
  String label = 'Work',
  String today = _today,
}) => memberTimeProblems((
  project: project,
  day: day,
  hourExists: hourExists,
  lastDay: lastDay,
  minutesText: typed,
  minutes: minutes,
  label: label,
), today: today);

/// A refusal of the server that names a [field] for a [reason].
Refusal _refused(String field, String reason, {String? state}) => Refusal(
  code: DkCode.dkg11,
  message: '$field $reason',
  details: jsonEncode({'field': field, 'reason': reason, 'state': ?state}),
);

/// A door that answers each operation with the next of what is queued for it: an answer or a refusal.
class _Door {
  final calls = <(String, Map<String, Object?>)>[];
  final queued = <String, List<Object>>{};

  Future<Map<String, Object?>> call(String w, String op, Map<String, Object?> data) async {
    calls.add((op, data));
    final next = queued[op];
    final answer = next == null || next.isEmpty ? const <String, Object?>{} : next.removeAt(0);
    if (answer is Map<String, Object?>) return answer;
    Error.throwWithStackTrace(answer, StackTrace.current);
  }

  List<String> get operations => [for (final (op, _) in calls) op];
}

MemberTimeDraft _draft(String id, {int minutes = 120}) =>
    MemberTimeDraft(id: id, project: 'p-1', day: _today, minutes: minutes, label: 'Work');

void main() {
  group('the rules', () {
    test('two hours of today are fine, and so are a whole day and the first and the last day', () {
      expect(_wrong(), isEmpty);
      expect(_wrong(typed: '24 h', minutes: 1440), isEmpty);
      expect(_wrong(day: '2026-03-01'), isEmpty);
      expect(_wrong(day: '2026-03-31', today: '2026-04-05'), isEmpty);
    });
    test('each fault stands at its field', () {
      expect(_wrong(project: null), {MemberTimeField.project: MemberTimeProblem.missing});
      expect(
        _wrong(
          project: const MemberProject(id: 'p', title: 'F', starts: '2026-03-01', closedOn: '2026-03-09'),
        ),
        {MemberTimeField.project: MemberTimeProblem.closed},
      );
      expect(_wrong(day: '2026-03-11'), {MemberTimeField.day: MemberTimeProblem.inFuture});
      expect(_wrong(day: '2026-02-28'), {MemberTimeField.day: MemberTimeProblem.outsideProject});
      expect(_wrong(day: '2026-03-31', lastDay: '2026-04-01', today: '2026-04-05'), {
        MemberTimeField.day: MemberTimeProblem.outsideProject,
      }, reason: 'the work goes on past the last day');
      expect(_wrong(hourExists: false), {MemberTimeField.atTime: MemberTimeProblem.noSuchHour});
      expect(_wrong(typed: ' ', minutes: null), {MemberTimeField.minutes: MemberTimeProblem.missing});
      expect(_wrong(typed: 'soon', minutes: null), {MemberTimeField.minutes: MemberTimeProblem.unread});
      expect(_wrong(minutes: 1441), {MemberTimeField.minutes: MemberTimeProblem.tooLarge});
      expect(_wrong(label: ' '), {MemberTimeField.label: MemberTimeProblem.missing});
      expect(_wrong(label: 'x' * 181), {MemberTimeField.label: MemberTimeProblem.tooLong});
      expect(_wrong(label: 'x' * 180), isEmpty);
    });
  });

  test('a refusal of the server stands at the same field, and a missing rate names no number', () {
    expect(memberTimeRefused(_refused('day', 'in_future')), (MemberTimeField.day, MemberTimeProblem.inFuture));
    expect(memberTimeRefused(_refused('day', 'outside_project')), (
      MemberTimeField.day,
      MemberTimeProblem.outsideProject,
    ));
    expect(memberTimeRefused(_refused('minutes', 'too_large')), (MemberTimeField.minutes, MemberTimeProblem.tooLarge));
    expect(memberTimeRefused(_refused('label', 'missing')), (MemberTimeField.label, MemberTimeProblem.missing));
    expect(memberTimeRefused(_refused('project', 'closed')), (MemberTimeField.project, MemberTimeProblem.closed));
    final rate = _refused('team', 'no_rate'), l10n = AppLocalizationsEn();
    expect(memberTimeRefused(rate), isNull);
    expect(
      memberTimeFailureText(l10n, rate),
      allOf(contains('must enter your rate first'), isNot(contains(RegExp(r'\d')))),
    );
    expect(memberTimeFailureText(l10n, _refused('id', 'posted')), l10n.memberTimeDecided);
    expect(memberTimeFailureText(l10n, _refused('id', 'not_ready', state: 'awaiting')), l10n.memberTimeWaits);
    expect(
      memberTimeFailureText(l10n, const Refusal(code: DkCode.dkn01, message: 'no', details: '{"reason": "team"}')),
      l10n.memberTimeNotTheirs,
    );
  });

  group('the door', () {
    test(
      'what is read is ordered, a state of later is told apart, and what is sent names no price, customer or worker',
      () async {
        final door = _Door()
          ..queued['mine'] = [
            {
              'projects': [
                {'id': 'p-1', 'title': 'Fair', 'starts': '2026-03-01', 'ends': null, 'closed_on': '2026-03-09'},
                {'id': 'p-2', 'title': 'Shop', 'starts': '2026-03-01', 'ends': null, 'closed_on': null},
              ],
              'entries': [
                for (final (id, day, state) in [
                  ('a', '2026-03-02', 'posted'),
                  ('b', '2026-03-05', 'returned'),
                  ('c', '2026-03-04', 'later'),
                ])
                  {
                    'id': id,
                    'project': 'p-1',
                    'day': day,
                    'at_time': null,
                    'minutes': 60,
                    'label': id,
                    'state': state,
                    'reason': null,
                  },
              ],
              'events': [
                {
                  'id': 'x',
                  'project': 'p-1',
                  'day': '2026-03-01',
                  'at_time': null,
                  'minutes': 60,
                  'label': 'x',
                  'done_on': '2026-03-01',
                },
                {
                  'id': 'y',
                  'project': 'p-1',
                  'day': '2026-03-08',
                  'at_time': null,
                  'minutes': 60,
                  'label': 'y',
                  'done_on': null,
                },
              ],
            },
          ];
        final repository = MemberTimeRepository(door.call);
        final book = await repository.mine('ws');
        expect([for (final p in book.open) p.id], ['p-2']);
        expect(
          [for (final t in book.newestFirst) (t.id, t.state)],
          [('b', MemberTimeState.returned), ('c', MemberTimeState.unknown), ('a', MemberTimeState.posted)],
        );
        expect([for (final t in book.openFirst) t.id], ['y', 'x']);
        await repository.add('ws', _draft('n'));
        expect(door.calls.last.$2.keys.toSet(), {'kind', 'id', 'project', 'day', 'at_time', 'minutes', 'label'});
      },
    );

    test('an answer that got lost: the same is sent under the same id, other values take the first back', () async {
      final door = _Door(), filing = MemberTimeFiling.fresh();
      final actions = MemberTimeActions(MemberTimeRepository(door.call));
      final lost = Exception('SocketException: Connection reset by peer');
      door.queued['add'] = [lost, lost, const Refusal(code: DkCode.dkg30, message: 'other content')];
      await expectLater(actions.save('ws', _draft(filing.id), filing), throwsA(anything));
      door.queued['submit'] = [_refused('id', 'not_ready', state: 'awaiting')];
      await actions.save('ws', _draft(filing.id, minutes: 60), filing);
      expect(door.operations, ['add', 'add', 'add', 'submit', 'withdraw', 'submit']);
      expect({for (final (_, data) in door.calls) data['id']}, {filing.id});
      expect(door.calls.last.$2['minutes'], 60);
    });

    test('what was accepted meanwhile is not changed', () async {
      final door = _Door()..queued['submit'] = [_refused('id', 'posted')];
      const time = MemberTime(
        id: 't',
        project: 'p-1',
        day: _today,
        minutes: 60,
        label: 'W',
        state: MemberTimeState.returned,
      );
      final actions = MemberTimeActions(MemberTimeRepository(door.call));
      await expectLater(
        actions.save('ws', _draft('t'), MemberTimeFiling.of(time)),
        throwsA(predicate<Object>(memberTimeDecided)),
      );
      expect(door.operations, ['submit']);
    });
  });
}
