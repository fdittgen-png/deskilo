// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages that name who leads a class: the answers read with their leaders, or with the practitioner alone from a server
// that knows none; the names joined as each language joins them; the class to book and its teacher filter; the public list,
// which may leave out the lead; the roster and the day with each one's role; and what a leader is offered: an organiser has
// the class in their own day and may ask for a substitute, and is offered neither its note nor a client's record, which a
// teacher beside the lead is.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/members/data/in_memory_client_records.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_note.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_substitute.dart';
import 'package:deskilo/features/sessions/domain/class_feed_from_json.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart' show PlanColumnSource;
import 'package:deskilo/features/sessions/presentation/class_booked_dialog.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/presentation/class_rows.dart';
import 'package:deskilo/features/sessions/presentation/session_leader_words.dart';
import 'package:deskilo/features/sessions/presentation/session_leaders_field.dart';
import 'package:deskilo/features/sessions/providers/session_note_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ana = SessionLeader('p-ana', name: 'Ana');
const _tom = SessionLeader('p-tom', name: 'Tom');
const _zoe = SessionLeader('p-zoe', role: LeaderRole.organiser, name: 'Zoé');
const _all = [_ana, _tom, _zoe];

const _leadersJson = [
  {'practitioner_id': 'p-ana', 'name': 'Ana', 'role': 'teacher'},
  {'practitioner_id': 'p-tom', 'name': 'Tom', 'role': 'teacher'},
  {'practitioner_id': 'p-zoe', 'name': 'Zoé', 'role': 'organiser'},
];

const _led = 'led-class';
const _anaOnly = 'ana-only';

Finder _key(String k) => find.byKey(ValueKey(k));

AppLocalizations _words(String language) => lookupAppLocalizations(Locale(language));

Matcher _refused(String code, [String? reason]) => isA<PostgrestException>()
    .having((e) => e.code, 'code', code)
    .having((e) => e.details, 'details', reason == null ? anything : contains('"$reason"'));

SessionRoster _session(String id, {List<SessionLeader> leaders = const [], int startsIn = 120}) => SessionRoster(
  sessionId: id,
  startsAt: kTestNow.add(Duration(minutes: startsIn)),
  endsAt: kTestNow.add(Duration(minutes: startsIn + 45)),
  state: RosterSessionState.scheduled,
  service: 'Pilates',
  practitioner: 'Ana',
  leaders: leaders,
  room: 'Studio A',
  capacity: 8,
  places: const [
    RosterPlace(bookingId: 'b-1', memberId: 'm-client', person: 'Claire', state: RosterPlaceState.booked),
  ],
);

/// The rosters of a class led by three and one of Ana's alone, as the practitioner [me] reads them.
InMemorySessionRoster _roster(String? me) => InMemorySessionRoster(
  sessions: [_session(_led, leaders: _all), _session(_anaOnly, startsIn: 180)],
  mine: {if (me == 'p-ana') _anaOnly},
  now: () => kTestNow,
)..practitioner = () => me;

ClassListing _listing(List<SessionLeader> leaders, {String id = 'one', String? teacher, String? practitioner}) => ClassListing(
  id: id,
  workspace: 'ws-1',
  service: 'Pilates',
  name: 'Studio Lumière',
  teacher: teacher,
  practitioner: practitioner,
  leaders: leaders,
  start: DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 12,
  left: 2,
);

/// A directory that answers [items] and is asked nothing else here.
class _Directory implements ClassDirectory {
  _Directory(this.items);

  final List<ClassListing> items;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async => ClassFeed(items: items);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One class of the two weeks to come, and the people of its business: Ana, who leads it, did not agree to be named.
class _Book implements SessionBookingPort {
  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) async => [
    BookableSession(
      id: _led,
      serviceName: 'Pilates',
      practitionerId: 'p-ana',
      startsAt: kTestNow.add(const Duration(days: 1)),
      endsAt: kTestNow.add(const Duration(days: 1, hours: 1)),
      capacity: 8,
      taken: 1,
    ),
  ];

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) async => const [];

  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) async => const {
    'p-ana': SessionTeacher(name: 'Ana', agreed: false),
    'p-tom': SessionTeacher(name: 'Tom'),
    'p-zoe': SessionTeacher(name: 'Zoé'),
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openDirectory(WidgetTester tester, List<ClassListing> items, {Size size = const Size(1200, 900)}) async {
  await pumpApp(
    tester,
    const ClassDirectoryPanel(),
    overrides: [
      ...formatPinOverrides(),
      clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 10, 9))),
      classDirectoryProvider.overrideWith((ref, _) => _Directory(items)),
    ],
    size: size,
  );
  await tester.pumpAndSettle();
}

/// Narrows the classes to those of [teacher].
Future<void> _ofTeacher(WidgetTester tester, String teacher) async {
  await pressBoardTool(tester, 'filters');
  await tester.tap(_key('board-choice-practitioner'));
  await tester.pumpAndSettle();
  expect(find.text('Zoé'), findsNothing, reason: 'an organiser is no teacher');
  await tester.tap(find.text(teacher).last);
  await tester.pumpAndSettle();
  await tester.tap(_key('board-filters-close'));
  await tester.pumpAndSettle();
}

/// Opens [route] on a phone 390 wide, as the practitioner [me] who may see the rosters.
Future<void> _pump(WidgetTester tester, String? me, String route, {double textScale = 1}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final roster = _roster(me);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        sessionNotePortProvider.overrideWithValue(
          InMemorySessionNotes(roster, rights: const {WorkspacePermission.viewRoster}),
        ),
        sessionSubstitutePortProvider.overrideWithValue(InMemorySessionSubstitute(roster)),
        enabledFeaturesSyncProvider.overrideWithValue(
          // filming is off: these pages are read with the true names
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
}

void main() {
  group('the answers', () {
    test('a class of the directory reads its leaders in their order; without them, the teacher alone', () {
      Map<String, Object?> row(Object? leaders) => {
        'id': 'c1', 'workspace': 'ws-1', 'service': 'Pilates', 'teacher': 'Ana', 'practitioner': 'p-ana',
        'start': '2026-12-14T09:00:00Z', 'end': '2026-12-14T10:00:00Z', 'left': 2,
        'leaders': ?leaders,
      };
      final read = classFeedFromJson({'items': [row(_leadersJson), row(null)]}).items;
      expect(read.first.leaders, _all);
      expect(read.first.leaderNames, ['Ana', 'Tom', 'Zoé']);
      expect([for (final t in read.first.teachers) t.id], ['p-ana', 'p-tom'], reason: 'an organiser is no teacher');
      expect(read.last.leaders, isEmpty);
      expect(read.last.leaderNames, ['Ana']);
      expect([for (final t in read.last.teachers) t.id], ['p-ana']);
    });

    test('the lead left out of a public answer leaves the others', () {
      final row = _listing(const [_tom, _zoe]);
      expect(row.leaderNames, ['Tom', 'Zoé']);
      expect(_listing(const []).leaderNames, isEmpty);
    });

    test('the day and the roster read them, and the roster keeps them when its places change or it closes', () async {
      final facts = {
        'session_id': 's1', 'starts_at': '2026-12-14T09:00:00Z', 'ends_at': '2026-12-14T10:00:00Z',
        'practitioner': 'Ana',
      };
      final day = RosterDaySession.fromJson({...facts, 'leaders': _leadersJson});
      final roster = SessionRoster.fromJson({...facts, 'places': const <Object?>[], 'leaders': _leadersJson});
      expect(day.leaders, _all);
      expect([for (final l in day.leaders) l.name], ['Ana', 'Tom', 'Zoé']);
      expect(roster.leaders, _all);
      expect(roster.withPlaces(const []).leaders, _all);
      expect(RosterDaySession.fromJson(facts).leaders, isEmpty);
      expect(SessionRoster.fromJson({...facts, 'places': const <Object?>[]}).leaders, isEmpty);

      final port = _roster(null)..close(_led);
      expect((await port.roster('ws-1', _led)).leaders, _all);
    });
  });

  group('the words', () {
    test('one, two and three names are joined as each language joins them', () {
      const names = {
        'en': ['with Ana', 'with Ana and Tom', 'with Ana, Tom and Zoé'],
        'de': ['mit Ana', 'mit Ana und Tom', 'mit Ana, Tom und Zoé'],
        'fr': ['avec Ana', 'avec Ana et Tom', 'avec Ana, Tom et Zoé'],
        'es': ['con Ana', 'con Ana y Tom', 'con Ana, Tom y Zoé'],
        'it': ['con Ana', 'con Ana e Tom', 'con Ana, Tom e Zoé'],
      };
      for (final MapEntry(key: language, value: expected) in names.entries) {
        expect([
          for (final n in [1, 2, 3]) leadersSentence(_words(language), ['Ana', 'Tom', 'Zoé'].take(n)),
        ], expected, reason: language);
      }
      expect(leadersSentence(_words('en'), const []), isNull);
      expect(leaderNamesJoined(_words('en'), const ['A', 'B', 'C', 'D']), 'A, B, C and D');
    });

    test('Spanish says "e" before a name that sounds like i', () {
      final es = _words('es');
      expect(leaderNamesJoined(es, const ['Ana', 'Inès']), 'Ana e Inès');
      expect(leaderNamesJoined(es, const ['Ana', 'Hilario']), 'Ana e Hilario');
      expect(leaderNamesJoined(es, const ['Ana', 'Hiedra']), 'Ana y Hiedra');
      expect(leaderNamesJoined(es, const ['Inès', 'Ana']), 'Inès y Ana');
    });
  });

  test('a class on a board names its leaders where they were read with it, else its practitioner; in a teacher\'s row only '
      'the others', () {
    const practitioners = [
      SessionPractitioner(id: 'p-ana', displayName: 'Ana'),
      SessionPractitioner(id: 'p-tom', displayName: 'Tom'),
      SessionPractitioner(id: 'p-zoe', displayName: 'Zoé'),
    ];
    String said(List<SessionLeader> leaders, {PlanColumnSource? rows, List<SessionPractitioner> known = practitioners}) =>
        classLeaders(_words('en'), rows, practitioners: known, leaders: leaders, practitionerId: 'p-ana');
    expect(said(_all), 'Ana, Tom and Zoé');
    expect(said(_all, rows: PlanColumnSource.rooms), 'Ana, Tom and Zoé');
    expect(said(const []), 'Ana');
    expect(said(_all, known: const []), isEmpty);
    expect(said(_all, rows: PlanColumnSource.practitioners), 'with Tom and Zoé');
    expect(said(const [_ana], rows: PlanColumnSource.practitioners), isEmpty);
    expect(said(const [], rows: PlanColumnSource.practitioners), isEmpty);
  });

  testWidgets('the confirmation of a booking names everybody the class is with', (tester) async {
    await pumpApp(
      tester,
      ClassBookedDialog(row: _listing(_all), format: const AppFormat(locale: 'en_GB', currencyCode: 'EUR')),
    );
    expect(find.text('with Ana, Tom and Zoé'), findsOneWidget);
  });

  group('the class to book', () {
    testWidgets('names one, two or three, and nobody where the server names nobody', (tester) async {
      await _openDirectory(tester, [
        _listing(const [], id: 'c0'),
        _listing(const [], id: 'c1', teacher: 'Ana', practitioner: 'p-ana'),
        _listing(const [_ana, _tom], id: 'c2', teacher: 'Ana', practitioner: 'p-ana'),
        _listing(_all, id: 'c3', teacher: 'Ana', practitioner: 'p-ana'),
      ]);
      Finder on(String id, String words) =>
          find.descendant(of: _key(id), matching: find.textContaining(words, findRichText: true));
      expect(on('c0', 'Teacher not named, Studio Lumière'), findsOneWidget);
      expect(on('c1', 'Ana, Studio Lumière'), findsOneWidget);
      expect(on('c2', 'Ana and Tom, Studio Lumière'), findsOneWidget);
      expect(on('c3', 'Ana, Tom and Zoé, Studio Lumière'), findsOneWidget);
    });

    testWidgets('the teacher filter finds a class under each teacher named, not under its organiser', (tester) async {
      await _openDirectory(tester, [
        _listing(_all, id: 'c3', teacher: 'Ana', practitioner: 'p-ana'),
        _listing(const [_ana], id: 'c1', teacher: 'Ana', practitioner: 'p-ana'),
      ]);
      await _ofTeacher(tester, 'Tom');
      expect(_key('c3'), findsOneWidget);
      expect(_key('c1'), findsNothing);
      await _ofTeacher(tester, 'Ana');
      expect(_key('c3'), findsOneWidget);
      expect(_key('c1'), findsOneWidget);
    });

    testWidgets('three long names fit a phone 390 wide with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _openDirectory(tester, [
        _listing(const [
          SessionLeader('a', name: 'Anastasia Papadopoulou-Winterbottom'),
          SessionLeader('b', name: 'Maximiliano Featherstonehaugh'),
          SessionLeader('c', role: LeaderRole.organiser, name: 'Bartholomew Oyelaran'),
        ]),
      ], size: const Size(390, 844));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('and Bartholomew Oyelaran'), findsOneWidget);
    });
  });

  group('the directory in memory', () {
    InMemoryClassDirectory directory({required bool manager}) => InMemoryClassDirectory(
      _Book(),
      () => kTestNow,
      'ws-1',
      (_) => 'Studio Lumière',
      () => 'm-client',
      manager: manager,
      audience: ClassAudience.members,
      leadersOf: (id) => id == _led ? _all : const [],
    );

    test('the public list names who agreed, without the lead who did not; the business names everybody', () async {
      final public = (await directory(manager: false).read(0)).items.single;
      expect(public.leaders, const [_tom, _zoe]);
      expect(public.teacher, isNull);
      expect(public.leaderNames, ['Tom', 'Zoé']);
      expect((await directory(manager: true).read(0)).items.single.leaderNames, ['Ana', 'Tom', 'Zoé']);
    });
  });

  group('whose class it is, in memory', () {
    Future<List<String>> mine(String? me) async => [
      for (final s in await _roster(me).day(
        'ws-1',
        from: kTestNow.subtract(const Duration(hours: 1)),
        to: kTestNow.add(const Duration(days: 1)),
      ))
        s.id,
    ];

    test('"Mine" is every class one leads, as teacher or organiser', () async {
      expect(await mine('p-ana'), [_led, _anaOnly]);
      expect(await mine('p-tom'), [_led]);
      expect(await mine('p-zoe'), [_led]);
      expect(await mine('p-other'), isEmpty);
      expect(await mine(null), isEmpty);
    });

    test('the note is a teacher\'s: refused to the organiser, written by a teacher beside the lead', () async {
      InMemorySessionNotes notes(String me) =>
          InMemorySessionNotes(_roster(me), rights: const {WorkspacePermission.viewRoster});
      expect(notes('p-zoe').read('ws-1', sessionId: _led),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.notAssigned.wire)));
      expect((await notes('p-tom').write('ws-1', sessionId: _led, text: 'Bring mats')).text, 'Bring mats');
    });

    test('a client\'s record is a teacher\'s: closed to the organiser, open to a teacher beside the lead', () async {
      var me = 'p-tom';
      var writer = 'm-owner';
      final records = InMemoryClientRecords(
        now: () => kTestNow,
        writer: () => writer,
        teaches: (_, member) {
          final roster = _roster(me);
          return roster.sessions.any((s) => roster.teaches(s.sessionId) && s.places.any((p) => p.memberId == member));
        },
      );
      final id = await records.create('ws-1',
          memberId: 'm-client', purpose: 'Back pain', category: ClientRecordCategory.operational, requestId: 'r1');
      writer = 'm-reader';
      expect((await records.read('ws-1', id)).memberId, 'm-client');
      expect(await records.recordsOf('ws-1', 'm-client'), hasLength(1));
      me = 'p-zoe';
      expect(records.read('ws-1', id), throwsA(_refused(DkCode.dkn01)));
      expect(await records.recordsOf('ws-1', 'm-client'), isEmpty);
    });

    test('each leader has one open request for a substitute of their own', () async {
      String? me = 'p-tom';
      final roster = InMemorySessionRoster(
        sessions: [_session(_led, leaders: _all)],
        mine: const {},
        now: () => kTestNow,
      )..practitioner = () => me;
      final port = InMemorySessionSubstitute(roster);
      await port.ask('ws-1', requestId: 'r1', sessionId: _led, note: '');
      expect(port.ask('ws-1', requestId: 'r2', sessionId: _led, note: ''),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.asked.wire)));
      me = 'p-zoe';
      await port.ask('ws-1', requestId: 'r3', sessionId: _led, note: '');
      expect(port.asked, hasLength(2));
      me = 'p-other';
      expect(port.ask('ws-1', requestId: 'r4', sessionId: _led, note: ''),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.unknown.wire)));
    });
  });

  testWidgets('the day names each leader and their role; the organiser finds the class in their own day', (tester) async {
    await _pump(tester, 'p-zoe', Routes.sessionRoster);
    expect(_key('roster-session-$_led'), findsOneWidget);
    expect(_key('roster-session-$_anaOnly'), findsNothing);
    expect(find.textContaining('Studio A\nAna, teacher\nTom, teacher\nZoé, organiser'), findsOneWidget);
    expect(_key('roster-substitute-$_led'), findsOneWidget, reason: 'whoever leads may ask for a substitute');
  });

  testWidgets('a class with one practitioner reads as before: the room and the name', (tester) async {
    await _pump(tester, 'p-ana', Routes.sessionRosterOf(_anaOnly));
    expect(find.textContaining('Studio A · Ana'), findsOneWidget);
    expect(find.textContaining('Ana, teacher'), findsNothing);
  });

  testWidgets('the roster names the roles, and offers its note to a teacher beside the lead', (tester) async {
    await _pump(tester, 'p-tom', Routes.sessionRosterOf(_led));
    expect(find.textContaining('Studio A\nAna, teacher\nTom, teacher\nZoé, organiser'), findsOneWidget);
    expect(_key('session-note'), findsOneWidget);
  });

  testWidgets('the roster offers no note to the organiser, who reads its people', (tester) async {
    await _pump(tester, 'p-zoe', Routes.sessionRosterOf(_led));
    expect(find.text('Claire'), findsOneWidget);
    expect(_key('session-note'), findsNothing);
  });

  testWidgets('the leaders of a class are edited beside the help that explains them', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: SessionLeadersField(
            leaders: const [_ana, _zoe],
            practitioners: const [SessionPractitioner(id: 'p-ana', displayName: 'Ana', serviceIds: {'yoga'})],
            serviceId: 'yoga',
            max: 6,
            onChanged: (_) {},
            fieldKey: 'leaders',
            keyPrefix: 'form',
          ),
        ),
      ),
    );
    final help = tester.widget<HelpDot>(find.byType(HelpDot));
    expect((help.topic, help.anchor), ('Teachers and organisers', HelpAnchor.sessionTimetableLeaders));
    final title = find.text('Teachers and organisers');
    expect(tester.getCenter(title).dy, closeTo(tester.getCenter(find.byType(HelpDot)).dy, 1));
  });

  testWidgets('the day and the roster hold on a phone 390 wide with large text', (tester) async {
    await _pump(tester, 'p-zoe', Routes.sessionRoster, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Zoé, organiser'), findsOneWidget);
    await _pump(tester, 'p-tom', Routes.sessionRosterOf(_led), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Tom, teacher'), findsOneWidget);
  });
}
