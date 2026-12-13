// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7, 1167) -- the booked class's question. A change of the draft carries its answer for the booked classes
// it touches (keep, move, cancel) as the server's draft holds it and back; the publication's answer names the classes
// moved and called off; the command keeps the answer on its change; the Demo's drafts move or cancel only what the
// answer says, refuse a removed class that would move (applying nothing), and answer a retry after a lost answer with
// the first publication, letting nobody go twice. The refusals are said in their words.
import 'package:deskilo/app/desk_planner/desk_planner_booked.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/time/workspace_calendar.dart'
    show workspaceLocationOf;
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/application/session_plan_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/supabase_session_change_sets.dart'
    show changeSetOf;
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _tuesday = 'demo-timetable-yoga-tuesday';
const _thursday = 'demo-timetable-yoga-thursday';
final _booked = DateTime(2026, 12, 17);

InMemorySessionTimetable _timetable() {
  final today = DateTime(2026, 12, 4);
  return InMemorySessionTimetable(
    today: () => today,
    location: () => workspaceLocationOf('Europe/Paris'),
    entries: demoSessionTimetable(today),
    booked: {
      _thursday: {_booked},
    },
  );
}

DatePlanned _date(
  DateChange? change, {
  BookedAnswer booked = BookedAnswer.keep,
  DateTime? on,
}) => DatePlanned(
  entryId: _thursday,
  expectedRevision: 1,
  recurrenceDate: on ?? _booked,
  change: change,
  booked: booked,
);

DateMoved get _later => DateMoved(date: _booked, startMinute: 19 * 60);

/// A port that loses the first publication's answer.
class _LosingPort extends InMemorySessionChangeSets {
  _LosingPort(super._timetable);

  final sent = <String>[];

  @override
  Future<PlanPublished> publish(
    String workspaceId, {
    required String id,
    required int revision,
    required String requestId,
  }) async {
    sent.add(requestId);
    final published = await super.publish(
      workspaceId,
      id: id,
      revision: revision,
      requestId: requestId,
    );
    if (sent.length == 1) throw StateError('the answer was lost');
    return published;
  }
}

void main() {
  test('a change carries its answer as the draft holds it, only when it is not keep, and reads back the same', () {
    final cancel = _date(const DateCancelled(), booked: BookedAnswer.cancel);
    final keep = _date(_later);
    expect(cancel.toItem()['booked'], 'cancel');
    expect(
      keep.toItem().containsKey('booked'),
      isFalse,
      reason: 'a draft without an answer reads as before',
    );
    final read = changeSetOf({
      'id': 'set-1',
      'revision': 1,
      'items': [
        cancel.toItem(),
        keep.toItem(),
        {...keep.toItem(), 'booked': 'later'},
      ],
    });
    expect(
      [for (final c in read.changes) c.booked],
      [BookedAnswer.cancel, BookedAnswer.keep, BookedAnswer.keep],
    );
    final moved = keep.withBooked(BookedAnswer.move) as DatePlanned;
    expect(moved.toItem(), {
      ...keep.toItem(),
      'booked': 'move',
    }, reason: 'the answer changes nothing else');
    expect(cancel.removes, isTrue);
    expect(keep.removes, isFalse);
    expect(bookedAnswersFor(cancel), [
      BookedAnswer.keep,
      BookedAnswer.cancel,
    ], reason: 'a removed class never moves');
    expect(bookedAnswersFor(keep), BookedAnswer.values);
  });

  test('the server\'s answer names the classes moved and called off; one before 1167 names none', () {
    final published = PlanPublished.fromJson(const {
      'applied': [
        {'position': 1},
      ],
      'kept': <Object?>[],
      'moved': [
        {
          'session_id': 's-2',
          'starts_at': '2026-12-17T18:00:00+00:00',
          'service_id': 'svc',
        },
      ],
      'called_off': [
        {
          'session_id': 's-1',
          'starts_at': '2026-12-10T17:30:00+00:00',
          'service_id': 'svc',
        },
      ],
    });
    expect(published.moved.single.sessionId, 's-2');
    expect(published.calledOff.single.sessionId, 's-1');
    final old = PlanPublished.fromJson(const {
      'applied': <Object?>[],
      'kept': <Object?>[],
    });
    expect(old.moved, isEmpty);
    expect(old.calledOff, isEmpty);
  });

  test('a change touches a booked class when the date or the entry it changes is booked', () {
    PlannedSession session(int booked) => PlannedSession(
      id: 's',
      serviceId: 'svc',
      serviceName: 'Yoga',
      practitionerId: 'p',
      startsAt: DateTime.utc(2026, 12, 17, 17, 30),
      endsAt: DateTime.utc(2026, 12, 17, 18, 30),
      capacity: 12,
      entryId: _thursday,
      recurrenceDate: _booked,
      booked: booked,
    );
    expect(plannerTouchesBooked(_date(_later), [session(2)]), isTrue);
    expect(plannerTouchesBooked(_date(_later), [session(0)]), isFalse);
    expect(
      plannerTouchesBooked(_date(_later, on: DateTime(2026, 12, 24)), [
        session(2),
      ]),
      isFalse,
    );
  });

  test('the command keeps the answer on its change', () async {
    final commands = SessionPlanCommands(
      InMemorySessionChangeSets(_timetable()),
    );
    await commands.plan(_ws, _date(_later));
    final answered = await commands.answer(_ws, 0, BookedAnswer.move);
    expect(answered.draft?.changes.single.booked, BookedAnswer.move);
    expect(
      (answered.draft?.changes.single as DatePlanned?)?.change,
      isA<DateMoved>(),
    );
  });

  test('the Demo moves or cancels only what the answer says; a retry after a lost answer gets the first publication', () async {
    final timetable = _timetable();
    final port = _LosingPort(timetable);
    var ids = 0;
    final commands = SessionPlanCommands(
      port,
      newId: () => 'req-${ids++}',
      isLost: (e) => e is StateError,
    );
    await commands.plan(
      _ws,
      _date(const DateCancelled(), booked: BookedAnswer.cancel),
    );
    final draft = (await commands.plan(
      _ws,
      DatePlanned(
        entryId: _tuesday,
        expectedRevision: 1,
        recurrenceDate: DateTime(2026, 12, 8),
        change: DateMoved(date: DateTime(2026, 12, 9), startMinute: 10 * 60),
        booked: BookedAnswer.move,
      ),
    )).draft!;
    expect((await commands.publish(_ws, draft)).lost, isTrue);
    final again = await commands.publish(_ws, draft);
    expect(port.sent, [
      'req-0',
      'req-0',
    ], reason: 'the retry is the same request');
    expect(
      again.published?.calledOff.single.sessionId,
      '$_thursday@2026-12-17',
    );
    expect(again.published?.kept, isEmpty);
    expect(
      again.published?.moved,
      isEmpty,
      reason: 'nobody booked the Tuesday: nothing moves with people',
    );
    expect(
      timetable.booked[_thursday],
      isEmpty,
      reason: 'the people of the cancelled date are let go once',
    );
  });

  test('the Demo refuses a removed class that would move with its people, and applies nothing', () async {
    final timetable = _timetable();
    final sets = InMemorySessionChangeSets(timetable);
    final draft = await sets.save(_ws, [
      DatePlanned(
        entryId: _tuesday,
        expectedRevision: 1,
        recurrenceDate: DateTime(2026, 12, 8),
        change: DateMoved(date: DateTime(2026, 12, 9), startMinute: 10 * 60),
      ),
      _date(const DateCancelled(), booked: BookedAnswer.move),
    ]);
    await expectLater(
      sets.publish(
        _ws,
        id: draft.id,
        revision: draft.revision,
        requestId: 'r1',
      ),
      throwsA(
        isA<PostgrestException>()
            .having((e) => e.code, 'code', DkCode.dko06)
            .having((e) => e.details, 'details', 'booked_move_removed')
            .having((e) => e.hint, 'hint', 'item:2'),
      ),
    );
    expect(
      (await timetable.entries(_ws))
          .firstWhere((e) => e.id == _tuesday)
          .revision,
      1,
      reason: 'nothing applied',
    );
    expect(timetable.booked[_thursday], {_booked});
  });

  test('the refusals are said in their words', () {
    registerSessionRefusals();
    final en = AppLocalizationsEn();
    expect(
      FeatureRefusals.wordsFor(en, DkCode.dko06, 'booked_move_removed'),
      en.refusalSessionBookedMoveRemoved,
    );
    expect(
      FeatureRefusals.wordsFor(en, DkCode.dko06, null),
      en.refusalSessionBookedChangeWaits,
    );
    expect(
      FeatureRefusals.wordsFor(en, DkCode.dko01, 'booked_unknown'),
      en.refusalSessionBookedUnknown,
    );
  });

  test('with the notices off, a cancel is applied all the same and the answer says nobody was notified', () async {
    final timetable = _timetable();
    final sets = InMemorySessionChangeSets(timetable, notifies: (_) => false);
    final draft = await sets.save(_ws, [_date(const DateCancelled(), booked: BookedAnswer.cancel)]);
    final published = await sets.publish(_ws, id: draft.id, revision: draft.revision, requestId: 'r1');
    expect(published.calledOff.single.sessionId, '$_thursday@2026-12-17');
    expect(published.notified, isFalse);
    expect(timetable.booked[_thursday], isEmpty, reason: 'the people are let go all the same');
    expect(PlanPublished.fromJson(const {'applied': <Object?>[], 'notified': false}).notified, isFalse);
    expect(PlanPublished.fromJson(const {'applied': <Object?>[]}).notified, isTrue, reason: 'a server before 1167 told');
  });
}
