// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's draft: a change as the server's draft holds it and back; a publication refused names
// its change; the Demo's drafts publish all or none, chain two changes to one entry and answer the same request once;
// a publication whose answer was lost is sent again with the same request id.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/application/session_plan_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/supabase_session_change_sets.dart' show changeSetOf;
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _tuesday = 'demo-timetable-yoga-tuesday';
const _thursday = 'demo-timetable-yoga-thursday';

InMemorySessionTimetable _timetable() {
  final today = DateTime(2026, 12, 4);
  return InMemorySessionTimetable(
    today: () => today,
    location: () => workspaceLocationOf('Europe/Paris'),
    entries: demoSessionTimetable(today),
  );
}

DatePlanned _moved(String entry, {int revision = 1, DateTime? on}) => DatePlanned(
  entryId: entry,
  expectedRevision: revision,
  recurrenceDate: on ?? DateTime(2026, 12, 8),
  change: DateMoved(date: DateTime(2026, 12, 9), startMinute: 10 * 60, roomId: 'demo-room-cabin'),
);

/// A port that loses the first publication's answer and records the request ids it was sent.
class _LosingPort extends InMemorySessionChangeSets {
  _LosingPort(super._timetable);

  final sent = <String>[];

  @override
  Future<int> publish(String workspaceId, {required String id, required int revision, required String requestId}) async {
    sent.add(requestId);
    final applied = await super.publish(workspaceId, id: id, revision: revision, requestId: requestId);
    if (sent.length == 1) throw StateError('the answer was lost');
    return applied;
  }
}

void main() {
  test('a change is what the server\'s draft holds, and reads back the same', () {
    final changes = <PlanChange>[
      _moved(_tuesday),
      DatePlanned(entryId: _thursday, expectedRevision: 1, recurrenceDate: DateTime(2026, 12, 10), change: const DateCancelled()),
      DatePlanned(
        entryId: _thursday,
        expectedRevision: 1,
        recurrenceDate: DateTime(2026, 12, 17),
        change: const DateRestaffed(practitionerId: 'demo-practitioner-tom'),
      ),
    ];
    final row = {
      'id': 'set-1',
      'revision': 2,
      'items': [for (final c in changes) c.toItem()],
    };
    final read = changeSetOf(row);
    expect(read.id, 'set-1');
    expect(read.revision, 2);
    expect([for (final c in read.changes) c.toItem()], row['items']);
    expect(changes.first.toItem()['change'], {
      'kind': 'moved',
      'moved_to_date': '2026-12-09',
      'moved_to_time': '10:00',
      'practitioner_id': null,
      'room_id': 'demo-room-cabin',
    });
  });

  test('a refusal names its change (from 0) and keeps the day a clash falls on', () {
    final r = PublishRefusal.of(code: DkCode.dko02, details: 'room_taken', hint: 'item:3 2026-12-09');
    expect((r.position, r.day, r.code, r.details), (2, '2026-12-09', DkCode.dko02, 'room_taken'));
    expect(PublishRefusal.of(code: DkCode.dko05, hint: 'item:1').position, 0);
    expect(PublishRefusal.of(code: DkCode.dko02, hint: '2026-12-09').position, isNull);
    expect(PublishRefusal.of(code: DkCode.dko02, hint: '2026-12-09').day, '2026-12-09');
  });

  test('the Demo publishes all or none: a stale second change leaves the first unapplied', () async {
    final timetable = _timetable();
    final sets = InMemorySessionChangeSets(timetable);
    final draft = await sets.save(_ws, [_moved(_tuesday), _moved(_thursday, revision: 7, on: DateTime(2026, 12, 10))]);
    await expectLater(
      sets.publish(_ws, id: draft.id, revision: draft.revision, requestId: 'r1'),
      throwsA(isA<PostgrestException>().having((e) => (e.code, e.hint), 'code', (DkCode.dko05, 'item:2'))),
    );
    expect(timetable.dateChangesOf(_tuesday), isEmpty, reason: 'nothing of the first change stays');
    expect((await timetable.entries(_ws)).firstWhere((e) => e.id == _tuesday).revision, 1);
    expect(await sets.draft(_ws), same(draft), reason: 'the draft stays as saved');
  });

  test('two changes to one entry chain; the same request answers once', () async {
    final timetable = _timetable();
    final sets = InMemorySessionChangeSets(timetable);
    final draft = await sets.save(_ws, [
      _moved(_tuesday),
      DatePlanned(entryId: _tuesday, expectedRevision: 1, recurrenceDate: DateTime(2026, 12, 15), change: const DateCancelled()),
    ]);
    expect(await sets.publish(_ws, id: draft.id, revision: draft.revision, requestId: 'r1'), 2);
    expect((await timetable.entries(_ws)).firstWhere((e) => e.id == _tuesday).revision, 3);
    expect(timetable.dateChangesOf(_tuesday).keys, [DateTime(2026, 12, 8), DateTime(2026, 12, 15)]);
    expect(await sets.draft(_ws), isNull, reason: 'a published draft is closed');
    expect(await sets.publish(_ws, id: draft.id, revision: draft.revision, requestId: 'r1'), 2);
    expect((await timetable.entries(_ws)).firstWhere((e) => e.id == _tuesday).revision, 3, reason: 'nothing twice');
  });

  test('a draft is saved whole over the revision read', () async {
    final sets = InMemorySessionChangeSets(_timetable());
    final first = await sets.save(_ws, [_moved(_tuesday)]);
    final second = await sets.save(_ws, const [], id: first.id, revision: first.revision);
    expect(second.revision, 2);
    await expectLater(
      sets.save(_ws, const [], id: first.id, revision: 1),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dko05)),
    );
  });

  test('the command plans into one draft, and a lost publication is sent again with the same request id', () async {
    final timetable = _timetable();
    final port = _LosingPort(timetable);
    var ids = 0;
    final commands = SessionPlanCommands(port, newId: () => 'req-${ids++}', isLost: (e) => e is StateError);
    await commands.plan(_ws, _moved(_tuesday));
    final planned = await commands.plan(_ws, _moved(_thursday, on: DateTime(2026, 12, 10)));
    expect(planned.draft?.changes, hasLength(2));
    final draft = planned.draft!;
    final lost = await commands.publish(_ws, draft);
    expect(lost.lost, isTrue);
    final again = await commands.publish(_ws, draft);
    expect(again.applied, 2);
    expect(port.sent, ['req-0', 'req-0'], reason: 'the second attempt is the same request');
    expect((await timetable.entries(_ws)).firstWhere((e) => e.id == _tuesday).revision, 2, reason: 'applied once');
  });
}
