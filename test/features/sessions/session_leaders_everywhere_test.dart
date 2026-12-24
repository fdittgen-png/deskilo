// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every place that names who leads a class names all of them, the lead first: the booking page with its filter by teacher,
// a person's own classes and commitments, the classes the desk books a client into, the planner's blocks and its day. A
// member is named only who agreed to be shown; a class with one leader reads as one; a server without the leaders leaves
// the lead alone; and while the app is filmed every name is an invented one, in labels and tooltips too.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/host_composition.dart' show HostEntry;
import 'package:deskilo/core/data/host_read.dart' show PersonalSource;
import 'package:deskilo/core/demo/data/demo_sessions.dart' show DemoSessionBooking;
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoStudioZone;
import 'package:deskilo/core/demo/seed/demo_studio_leaders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart' show recordingName;
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/me/application/personal_commitments.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/supabase_session_booking.dart';
import 'package:deskilo/features/sessions/domain/client_booking.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart' show SessionPractitioner;
import 'package:deskilo/features/sessions/presentation/client_service_list.dart';
import 'package:deskilo/features/sessions/presentation/my_session_list_row.dart';
import 'package:deskilo/features/sessions/presentation/session_booking_screen.dart';
import 'package:deskilo/features/sessions/providers/client_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/recorded_sessions.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show sessionPlanReaderProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/demo_classes.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';
import '../../helpers/screens/demo_studio.dart';

const _json = [
  {'practitioner_id': 'p-ana', 'name': 'Ana', 'role': 'teacher'},
  {'practitioner_id': 'p-tom', 'name': 'Tom', 'role': 'teacher'},
  {'practitioner_id': 'p-zoe', 'name': 'Zoé', 'role': 'organiser'},
];

const _ids = [
  SessionLeader('p-ana'),
  SessionLeader('p-tom'),
  SessionLeader('p-zoe', role: LeaderRole.organiser),
];

const _phone = Size(390, 1600);
const _desk = Size(1440, 900);

/// What the planner calls the Demo's class of three.
const _demoAll = 'Dalia Okafor, Emil Brandt and Ada Lindqvist';

Finder _key(String k) => find.byKey(ValueKey(k));

/// The classes to book: one led by three, one of Tom's alone, one from a server that names the practitioner only.
class _Book implements SessionBookingPort {
  _Book(this.people);

  final Map<String, SessionTeacher> people;

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) async => [
    for (final (at, (id, lead, leaders)) in const [
      ('led', 'p-ana', _ids),
      ('alone', 'p-tom', [SessionLeader('p-tom')]),
      ('old', 'p-ana', <SessionLeader>[]),
    ].indexed)
      BookableSession(
        id: id,
        serviceName: 'Pilates',
        practitionerId: lead,
        leaders: leaders,
        roomName: 'Studio A',
        startsAt: kTestNow.add(Duration(days: 1, hours: at)),
        endsAt: kTestNow.add(Duration(days: 1, hours: at + 1)),
        capacity: 8,
      ),
  ];

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) async => const [];

  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) async => people;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The planner's one class, led by three.
class _Plan implements SessionPlanReader {
  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async => [
    if (!kTestNow.isBefore(from) && kTestNow.isBefore(to))
      PlannedSession(
        id: 'led',
        serviceId: 'v-1',
        serviceName: 'Pilates',
        practitionerId: 'p-ana',
        leaders: _ids,
        startsAt: kTestNow,
        endsAt: kTestNow.add(const Duration(hours: 1)),
        capacity: 8,
      ),
  ];
}

const _everybody = {
  'p-ana': SessionTeacher(name: 'Ana', agreed: false),
  'p-tom': SessionTeacher(name: 'Tom'),
  'p-zoe': SessionTeacher(name: 'Zoé', agreed: false),
};

/// The booking page as whoever is told [people] sees it.
Future<void> _pumpBooking(
  WidgetTester tester,
  Size size,
  Map<String, SessionTeacher> people, {
  bool filming = false,
}) async {
  await pumpApp(
    tester,
    const SessionBookingScreen(),
    size: size,
    overrides: [
      ...standardTestOverrides(sessionBooking: _Book(people)),
      enabledFeaturesSyncProvider.overrideWithValue(
        WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
      ),
      recordingSwitch(start: filming).override,
    ],
  );
  await tester.pumpAndSettle();
}

/// What the class [id] says on the booking page: its card on a phone, its teacher's cell at the desk.
String _said(WidgetTester tester, Size size, String id) => size == _desk
    ? tester.widget<Text>(_key('session-teacher-$id')).data!
    : (tester.widget<ListTile>(_key('session-$id')).subtitle! as Text).data!.split('\n')[1].split(' · ').last;

Map<String, Object?> _mineJson({Object? leaders}) => {
  'id': 'b-1',
  'workspace_id': 'ws-1',
  'workspace_name': 'Studio Lumière',
  'session_id': 's-1',
  'service_id': 'v-1',
  'service_name': 'Pilates',
  'practitioner_name': 'Ana',
  'room_name': 'Studio A',
  'starts_at': kTestNow.add(const Duration(minutes: 30)).toIso8601String(),
  'ends_at': kTestNow.add(const Duration(minutes: 90)).toIso8601String(),
  'state': 'booked',
  'can_check_in': false,
  'leaders': ?leaders,
};

MySessionItem _mine({Object? leaders}) => MySessionItem.fromJson(_mineJson(leaders: leaders), context: 'test');

/// The two reads of the table `sessions` against a server that [knows] who leads a class, and the reads it was asked.
({SupabaseClient client, List<String> selects}) _server({required bool knows}) {
  final selects = <String>[];
  final client = SupabaseClient(
    'http://localhost',
    'key',
    httpClient: MockClient((request) async {
      http.Response answer(Object? body, [int status = 200]) => http.Response(
        jsonEncode(body),
        status,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8', 'content-range': '0-0/1'},
      );
      if (request.url.path.endsWith('/rpc/session_places_v1')) return answer(const <Object>[]);
      final select = request.url.queryParameters['select'] ?? '';
      selects.add(select);
      if (select.contains('session_leaders') && !knows) {
        return answer({'code': PgCode.pgrstNoRelationship, 'message': 'no relationship', 'details': null, 'hint': null}, 400);
      }
      return answer([
        {
          'id': 's-1',
          'service_id': 'v-1',
          'practitioner_id': 'p-ana',
          'starts_at': '2026-12-14T09:00:00Z',
          'ends_at': '2026-12-14T10:00:00Z',
          'capacity': 8,
          'state': 'scheduled',
          'session_bookings': const <Object>[],
          if (knows)
            'session_leaders': [
              {'practitioner_id': 'p-zoe', 'role': 'organiser', 'position': 2},
              {'practitioner_id': 'p-ana', 'role': 'teacher', 'position': 0},
              {'practitioner_id': 'p-tom', 'role': 'teacher', 'position': 1},
            ],
        },
      ]);
    }),
  );
  addTearDown(client.dispose);
  return (client: client, selects: selects);
}

void main() {
  group('what the server answers', () {
    final from = DateTime.utc(2026, 12, 14);
    final to = DateTime.utc(2026, 12, 15);

    test('the classes and the plan are read with their leaders in one read each, in their order', () async {
      final server = _server(knows: true);
      final class_ = (await SupabaseSessionBooking(server.client).upcoming('ws-1', from: from, to: to)).single;
      final planned = (await SupabaseSessionPlan(server.client).sessions('ws-1', from: from, to: to)).single;
      expect(class_.leaders, _ids);
      expect(class_.teacherIds, ['p-ana', 'p-tom'], reason: 'an organiser is nobody\'s teacher');
      expect(planned.leaders, _ids);
      expect(server.selects, hasLength(2));
    });

    test('a server that knows no leaders is read without them: the lead alone', () async {
      final server = _server(knows: false);
      final class_ = (await SupabaseSessionBooking(server.client).upcoming('ws-1', from: from, to: to)).single;
      final planned = (await SupabaseSessionPlan(server.client).sessions('ws-1', from: from, to: to)).single;
      expect(class_.leaders, isEmpty);
      expect(class_.teacherIds, ['p-ana']);
      expect(planned.leaders, isEmpty);
      expect(planned.leaderNamesIn(const {'p-ana': 'Ana'}), ['Ana']);
    });

    test('a person\'s own class names everybody, the lead even where the list leaves them out, or the lead alone', () {
      expect(_mine(leaders: _json).leaderNames, ['Ana', 'Tom', 'Zoé']);
      expect(_mine(leaders: [_json[1]]).leaderNames, ['Ana', 'Tom'], reason: 'the lead did not agree to be shown');
      expect(_mine(leaders: const <Object>[]).leaderNames, ['Ana']);
      expect(_mine().leaderNames, ['Ana'], reason: 'an older server');
    });

    test('a class for a client names everybody, or the lead alone', () {
      ClientClassDate date({Object? leaders}) => ClientClass.fromJson({
        'id': 'v-1',
        'name': 'Pilates',
        'dates': [
          {
            'session_id': 's-1',
            'starts_at': '2026-12-14T09:00:00Z',
            'ends_at': '2026-12-14T10:00:00Z',
            'practitioner': 'Ana',
            'capacity': 8,
            'taken': 2,
            'leaders': ?leaders,
          },
        ],
      }).dates.single;
      expect(date(leaders: _json).leaderNames, ['Ana', 'Tom', 'Zoé']);
      expect(date().leaderNames, ['Ana']);
    });

    test('while the app is filmed no true name is left', () {
      const keys = (byId: {'p-ana': 'm-ana', 'p-tom': 'm-tom'}, byName: {'ana': 'm-ana', 'tom': 'm-tom'});
      final filmed = recordingMySession(_mine(leaders: [_json[1]]), keys);
      expect(filmed.leaderNames, hasLength(2));
      expect(filmed.leaderNames.first, filmed.practitionerName, reason: 'the lead has one invented name');
      expect(filmed.leaderNames.toSet().intersection({'Ana', 'Tom'}), isEmpty);
      final unread = recordingMySession(_mine(leaders: _json), noPractitionerKeys);
      expect(unread.leaderNames.toSet().intersection({'Ana', 'Tom', 'Zoé'}), isEmpty);
    });
  });

  for (final size in const [_phone, _desk]) {
    final at = size.width.toInt();
    testWidgets('at $at the booking page names everybody to the desk, the lead first', (tester) async {
      await _pumpBooking(tester, size, _everybody);
      expect(_said(tester, size, 'led'), 'Ana, Tom and Zoé');
      expect(_said(tester, size, 'alone'), 'Tom', reason: 'one leader reads as one');
      expect(_said(tester, size, 'old'), 'Ana', reason: 'a server without the leaders');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $at a member is named only who agreed to be shown', (tester) async {
      await _pumpBooking(tester, size, const {'p-tom': SessionTeacher(name: 'Tom')});
      expect(_said(tester, size, 'led'), 'Tom');
      expect(_said(tester, size, 'old'), 'Teacher not named');
      expect(find.textContaining('Ana'), findsNothing);
      expect(find.textContaining('Zoé'), findsNothing);
    });

    testWidgets('at $at a class is found by each of its teachers, and by no organiser', (tester) async {
      await _pumpBooking(tester, size, _everybody);
      final prefix = size == _desk ? 'session-class-' : 'session-';
      expect(_key('records-chip-practitioner-p-zoe'), findsNothing);
      await tester.ensureVisible(_key('records-chip-practitioner-p-tom'));
      await tester.tap(_key('records-chip-practitioner-p-tom'));
      await tester.pumpAndSettle();
      expect(_key('${prefix}led'), findsOneWidget, reason: 'Tom teaches it beside the lead');
      expect(_key('${prefix}alone'), findsOneWidget);
      expect(_key('${prefix}old'), findsNothing);
    });

    testWidgets('at $at the filmed booking page shows no true name, nor says one', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpBooking(tester, size, _everybody, filming: true);
      final said = _said(tester, size, 'led');
      expect(said, contains(' and '), reason: 'three invented names');
      for (final name in const ['Ana', 'Tom', 'Zoé']) {
        expect(said, isNot(contains(name)));
        expect(find.bySemanticsLabel(RegExp('\\b$name\\b')), findsNothing);
        expect(find.byTooltip(name), findsNothing);
      }
      semantics.dispose();
    });
  }

  testWidgets('the act of a class says who leads it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpBooking(tester, _phone, _everybody);
    expect(find.bySemanticsLabel(RegExp('Ana, Tom and Zoé')), findsWidgets);
    semantics.dispose();
  });

  /// The row of one's own class in My sessions, [item] as the host answered it.
  Future<void> pumpMine(WidgetTester tester, MySessionItem item) => pumpApp(
    tester,
    Scaffold(
      body: MySessionListRow(
        entry: HostEntry(item: item, source: 'inst-a'),
        host: const PersonalSource(installationId: 'inst-a', workspaceIds: ['ws-1']),
        afterChange: () {},
      ),
    ),
    size: _phone,
    overrides: standardTestOverrides(),
  );

  testWidgets('My sessions names everybody on the row and in what a screen reader says', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpMine(tester, _mine(leaders: _json));
    expect(find.text('Ana, Tom and Zoé · Studio A · Studio Lumière'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Studio A, Ana, Tom and Zoé, Studio Lumière')), findsWidgets);
    semantics.dispose();
  });

  testWidgets('My sessions names one leader as one', (tester) async {
    await pumpMine(tester, _mine());
    expect(find.text('Ana · Studio A · Studio Lumière'), findsOneWidget);
  });

  test('a commitment carries everybody, and its lead as who gives it', () {
    final of3 = commitmentOfSession(_mine(leaders: _json), now: kTestNow)!;
    expect(of3.leaderNames, ['Ana', 'Tom', 'Zoé']);
    expect(of3.givenBy, 'Ana');
    final of1 = commitmentOfSession(_mine(), now: kTestNow)!;
    expect(of1.leaderNames, ['Ana']);
  });

  testWidgets('the dates a client is booked into name everybody', (tester) async {
    ClientClassDate date(String id, List<SessionLeader> leaders) => ClientClassDate(
      sessionId: id,
      startsAt: kTestNow,
      endsAt: kTestNow.add(const Duration(hours: 1)),
      practitioner: 'Ana',
      capacity: 8,
      taken: 2,
      leaders: leaders,
    );
    final offered = ClientClass(id: 'v-1', name: 'Pilates', dates: [
      date('led', const [SessionLeader('p-ana', name: 'Ana'), SessionLeader('p-tom', name: 'Tom')]),
      date('old', const []),
    ]);
    await pumpApp(
      tester,
      Scaffold(body: ClientClassDates(workspaceId: 'ws-1', offered: offered)),
      size: _phone,
      overrides: standardTestOverrides(),
    );
    String said(String id) => (tester.widget<ListTile>(_key('client-date-$id')).subtitle! as Text).data!;
    expect(said('led'), startsWith('Ana and Tom · '));
    expect(said('old'), startsWith('Ana · '));
  });

  for (final size in const [_phone, _desk]) {
    testWidgets('at ${size.width.toInt()} the filmed planner names invented people, in label and tooltip too', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(
              sessionResources: InMemorySessionResources(
                offered: (_, _) async => true,
                practitioners: const {
                  'ws-1': [
                    SessionPractitioner(id: 'p-ana', displayName: 'Ana Vraie'),
                    SessionPractitioner(id: 'p-tom', displayName: 'Tom Vrai'),
                    SessionPractitioner(id: 'p-zoe', displayName: 'Zoé Vraie'),
                  ],
                },
              ),
            ),
            sessionPlanReaderProvider.overrideWithValue(_Plan()),
            enabledFeaturesSyncProvider.overrideWithValue(
              WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
            ),
            recordingSwitch(start: true).override,
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final day = kTestNow.toIso8601String().substring(0, 10);
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/calendar?board=sessions&view=day&day=$day');
      await tester.pumpAndSettle();

      final said = [
        for (final w in tester.widgetList<Text>(find.byType(Text))) w.data ?? '',
        for (final w in tester.widgetList<Tooltip>(find.byType(Tooltip))) w.message ?? '',
        for (final w in tester.widgetList<Semantics>(find.byType(Semantics))) w.properties.label ?? '',
      ];
      expect(said.where((s) => s.contains('Vrai')), isEmpty);
      final three = [for (final id in const ['p-ana', 'p-tom', 'p-zoe']) recordingName(id, 'x')];
      expect(said, contains(contains('${three[0]}, ${three[1]} and ${three[2]}')));
    });
  }

  group('the Demo\'s class of three', () {
    /// The planner of the week or the day of that class.
    String planner(String view, {String columns = ''}) {
      final starts = demoStudioLedClassStart(demoDateOf(demoSeedNow));
      final day = tz.TZDateTime.from(starts, workspaceLocationOf(demoStudioZone)).toIso8601String().substring(0, 10);
      return '/calendar?board=sessions&day=$day&view=$view$columns';
    }

    testWidgets('its planner block shows the lead and how many more, and says all of them', (tester) async {
      tester.view.physicalSize = _desk;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final outer = await enterDemoStudio(tester);
      final demo = await pumpDemoStudio(tester, outer, location: planner('day'));

      final block = find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').contains(_demoAll));
      expect(block, findsOneWidget);
      expect(find.descendant(of: block, matching: find.text('Dalia Okafor')), findsOneWidget);
      expect(find.descendant(of: block, matching: find.text('+2')), findsOneWidget);
      expect(
        tester.widget<Tooltip>(find.descendant(of: block, matching: find.byType(Tooltip))).message,
        contains(_demoAll),
      );
      expect(find.text('+0'), findsNothing, reason: 'a class with one leader shows the one name');

      // by practitioner it stands in the column of its lead alone
      demo.read(routerProvider).go(planner('day', columns: '&cols=practitioners'));
      await tester.pumpAndSettle();
      expect(block, findsOneWidget);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('its day on a phone names everybody', (tester) async {
      tester.view.physicalSize = _phone;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final outer = await enterDemoStudio(tester);
      await pumpDemoStudio(tester, outer, location: planner('day'));
      expect(find.textContaining(_demoAll), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('it is booked, offered for a client and kept among one\'s own classes under the same names', (tester) async {
      tester.view.physicalSize = _desk;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final outer = await enterDemoStudio(tester);
      final demo = await pumpDemoStudio(tester, outer, location: Routes.sessionBooking);
      const names = ['Dalia Okafor', 'Emil Brandt', 'Ada Lindqvist'];
      final workspace = demo.read(currentWorkspaceProvider).value!.id;

      final offered = await demo.read(clientBookingPortProvider).options(workspace);
      expect(
        [for (final c in offered.classes) for (final d in c.dates) if (d.sessionId == demoStudioLedClassId(demoDateOf(demoSeedNow))) d.leaderNames],
        [names],
      );

      final book = demo.read(sessionBookingPortProvider);
      final me = demo.read(myMemberProvider).value!.id;
      final led = (await book.upcoming(workspace, from: demoSeedNow, to: demoSeedNow.add(const Duration(days: 14))))
          .singleWhere((s) => s.id == demoStudioLedClassId(demoDateOf(demoSeedNow)));
      expect(led.leaders, demoStudioThursdayLeaders);
      await book.book(workspace, requestId: 'r-1', sessionId: led.id, memberId: me);
      final mine = (book as DemoSessionBooking).mineOf(me, workspaceId: workspace, workspaceName: 'Studio Brighton');
      expect([for (final i in mine) if (i.sessionId == led.id) i.leaderNames], [names]);
    });
  });
}
