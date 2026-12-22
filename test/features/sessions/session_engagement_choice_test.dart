// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The engagement a session is given under, as the app and its in-memory store find it (the server's rules): one person
// employed for one service and contracted for another gives each under the right one; with two in force nothing is
// guessed; "not stated" counts only when nothing stated covers the session; a choice names an engagement in force for that
// session, over the revision it was read at; ending an engagement lists its sessions still to come; a completed session
// keeps the engagement it had; and the wire is read and written as the server says it.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/data/in_memory_practitioner_engagements.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_engagements.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/session_engagement_choice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _employed = PractitionerEngagement(
  id: 'e-employed',
  practitionerId: 'p-dalia',
  kind: EngagementKind.employee,
  validFrom: DateTime(2026),
  serviceIds: const {'s-yoga'},
);
final _contracted = PractitionerEngagement(
  id: 'e-contract',
  practitionerId: 'p-dalia',
  kind: EngagementKind.contractor,
  validFrom: DateTime(2026),
  serviceIds: const {'s-lesson'},
);
final _owner = PractitionerEngagement(
  id: 'e-owner',
  practitionerId: 'p-dalia',
  kind: EngagementKind.owner,
  validFrom: DateTime(2026),
);
const _unstated = PractitionerEngagement(
  id: 'e-before',
  practitionerId: 'p-dalia',
  kind: EngagementKind.unstated,
);

HeldSession _session(
  String id,
  String service,
  DateTime at, {
  bool completed = false,
}) => HeldSession(
  id: id,
  practitionerId: 'p-dalia',
  practitionerName: 'Dalia',
  serviceId: service,
  serviceName: service,
  startsAt: at,
  completed: completed,
);

Future<String?> _refusal(Future<void> Function() action) async {
  try {
    await action();
    return null;
  } on PostgrestException catch (e) {
    return '${e.code} ${e.details}';
  }
}

void main() {
  final day = DateTime(2026, 12, 23);

  test('one person employed for one service and contracted for another gives each under the right one', () {
    final held = [_unstated, _employed, _contracted];
    expect(engagementsInForce(held, serviceId: 's-yoga', day: day), [
      _employed,
    ]);
    expect(engagementsInForce(held, serviceId: 's-lesson', day: day), [
      _contracted,
    ]);
  });

  test('"not stated" counts only when nothing stated covers the session', () {
    expect(
      engagementsInForce(
        [_unstated, _employed],
        serviceId: 's-massage',
        day: day,
      ),
      [_unstated],
    );
    expect(engagementsInForce([_unstated], serviceId: 's-yoga', day: day), [
      _unstated,
    ]);
  });

  test('an ended engagement covers nothing after its end', () {
    final ended = PractitionerEngagement(
      id: 'e-ended',
      practitionerId: 'p-dalia',
      kind: EngagementKind.owner,
      validFrom: DateTime(2026),
      validUntil: DateTime(2026, 12, 23),
    );
    expect(
      engagementsInForce(
        [ended],
        serviceId: 's-yoga',
        day: DateTime(2026, 12, 22),
      ),
      [ended],
    );
    expect(engagementsInForce([ended], serviceId: 's-yoga', day: day), isEmpty);
  });

  group('the store', () {
    late InMemoryPractitionerEngagements engagements;
    late InMemorySessionEngagements sessions;

    setUp(() {
      engagements = InMemoryPractitionerEngagements(
        engagements: {
          'ws-1': [_employed, _contracted, _owner],
        },
      );
      sessions = InMemorySessionEngagements(
        engagements: engagements,
        now: () => DateTime(2026, 12, 21),
        sessions: {
          'ws-1': [
            _session('class', 's-yoga', day.add(const Duration(hours: 10))),
            _session('lesson', 's-lesson', day.add(const Duration(hours: 12))),
            _session(
              'done',
              's-lesson',
              DateTime(2026, 12, 20, 9),
              completed: true,
            ),
          ],
        },
      );
    });

    test('with two in force nothing is guessed, and the session waits with both to choose from', () async {
      expect(await sessions.engagementOf('ws-1', 'class'), isNull);
      final waiting = await sessions.waiting('ws-1');
      expect(waiting.map((w) => w.sessionId), ['class', 'lesson']);
      expect(waiting.first.why, SessionEngagementWait.choose);
      expect(
        {for (final c in waiting.first.choices) c.kind},
        {EngagementKind.employee, EngagementKind.owner},
      );
    });

    test('a choice names an engagement in force for the session, over the revision it was read at', () async {
      expect(
        await _refusal(
          () => sessions.choose(
            'ws-1',
            'class',
            'e-contract',
            expectedRevision: 1,
          ),
        ),
        '${DkCode.dko01} engagement_not_in_force',
      );
      expect(
        await _refusal(
          () => sessions.choose(
            'ws-1',
            'class',
            'e-employed',
            expectedRevision: 0,
          ),
        ),
        '${DkCode.dko05} session_changed',
      );
      expect(
        await _refusal(
          () => sessions.choose(
            'ws-1',
            'class',
            'e-employed',
            expectedRevision: 1,
          ),
        ),
        isNull,
      );
      expect(await sessions.engagementOf('ws-1', 'class'), 'e-employed');
      expect(
        (await sessions.waiting('ws-1')).map((w) => w.sessionId),
        isNot(contains('class')),
      );
    });

    test('ending an engagement lists its sessions still to come, and a completed session keeps its own', () async {
      engagements.apply(
        'ws-1',
        'p-dalia',
        EngagementChanges(ended: {'e-owner': DateTime(2026, 12, 22)}),
      );
      await sessions.choose('ws-1', 'class', 'e-employed', expectedRevision: 1);
      engagements.apply(
        'ws-1',
        'p-dalia',
        EngagementChanges(ended: {'e-employed': DateTime(2026, 12, 22)}),
      );
      final waiting = await sessions.waiting('ws-1');
      final ended = waiting.firstWhere((w) => w.sessionId == 'class');
      expect(
        (ended.why, ended.engagementKind, ended.choices.length),
        (SessionEngagementWait.ended, EngagementKind.employee, 0),
      );
      expect(waiting.map((w) => w.sessionId), isNot(contains('done')));
      expect(
        await _refusal(
          () => sessions.choose('ws-1', 'done', 'e-owner', expectedRevision: 1),
        ),
        '${DkCode.dko01} engagement_frozen',
      );
    });
  });

  test('the wire: the services an engagement covers, and a waiting session with its choices', () {
    expect(
      EngagementDraft(
        kind: EngagementKind.owner,
        validFrom: DateTime(2026),
        serviceIds: const {'s-yoga'},
      ).toJson(),
      containsPair('service_ids', ['s-yoga']),
    );
    expect(
      EngagementDraft(
        kind: EngagementKind.owner,
        validFrom: DateTime(2026),
      ).toJson().containsKey('service_ids'),
      isFalse,
    );
    expect(
      PractitionerEngagement.fromJson(const {
        'id': 'e',
        'practitioner_id': 'p',
        'kind': 'owner',
        'service_ids': ['s-yoga'],
      }).serviceIds,
      {'s-yoga'},
    );
    final w = SessionEngagementWaiting.fromJson(const {
      'session_id': 's-1',
      'revision': 3,
      'starts_at': '2026-12-23T10:00:00Z',
      'service_name': 'Yoga',
      'practitioner_name': 'Emil',
      'engagement_id': null,
      'engagement_kind': null,
      'choices': [
        {
          'id': 'e-1',
          'kind': 'owner',
          'valid_from': '2026-01-01',
          'valid_until': null,
        },
        {
          'id': 'e-2',
          'kind': 'contractor',
          'valid_from': '2026-01-01',
          'valid_until': null,
        },
      ],
    });
    expect((w.revision, w.why), (3, SessionEngagementWait.choose));
    expect(w.choices.map((c) => c.kind), [
      EngagementKind.owner,
      EngagementKind.contractor,
    ]);
  });
}
