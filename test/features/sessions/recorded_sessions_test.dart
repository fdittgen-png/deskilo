// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The practitioners and the clients of the sessions while the app is being filmed: one person has one invented name on
// every page, which is the one of the lists of members, and a change still goes to the true person.
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/sessions/domain/session_engagement_choice.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/presentation/session_practitioners_screen.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart'
    show appointmentServicesProvider, sessionClientSearchProvider, sessionTeachersProvider;
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart' show rosterDayProvider, sessionRosterProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

/// Ana is a member of the business who teaches, Ben teaches and is no member.
const _ana = SessionPractitioner(id: 'p-ana', displayName: 'Ana Vraie', memberId: 'm-ana', linkedToMember: true);
const _ben = SessionPractitioner(id: 'p-ben', displayName: 'Ben Vrai', publicLines: 'Ben teaches on Mondays');

/// Ana leads and Ben organises, as an answer names them.
const _led = [
  SessionLeader('p-ana', name: 'Ana Vraie'),
  SessionLeader('p-ben', role: LeaderRole.organiser, name: 'Ben Vrai'),
];

/// The timetable of a business: one entry the two lead, and one date of it.
class _Timetable extends InMemorySessionTimetable {
  _Timetable() : super(today: () => DateTime(2026, 12, 24), location: () => tz.UTC);

  @override
  Future<EntryLeaders?> leadersOf(String workspaceId, String entryId, {DateTime? on}) async => const EntryLeaders(
    leaders: _led,
    capacity: 5,
    maxLeaders: 4,
    date: DateLeaders(leaders: _led, capacity: 3, ownCapacity: true, booked: 2),
  );
}

/// The bookings of a business, answering only what these tests read.
class _Bookings implements SessionBookingPort {
  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) async =>
      const {'p-ana': SessionTeacher(name: 'Ana Vraie'), 'p-ben': SessionTeacher(name: 'Ben Vrai')};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The appointments of a business: one service both practitioners give.
class _Appointments implements AppointmentPort {
  @override
  Future<List<AppointmentService>> services(String workspaceId) async => const [
    AppointmentService(id: 's', name: 'Lesson', durationMinutes: 60, practitioners: [
      AppointmentPractitioner(id: 'p-ana', name: 'Ana Vraie'),
      AppointmentPractitioner(id: 'p-ben', name: 'Ben Vrai'),
    ]),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One session waiting for its engagement; it carries the name of its practitioner and no id.
class _Waiting implements SessionEngagementPort {
  @override
  Future<List<SessionEngagementWaiting>> waiting(String workspaceId) async => [
    SessionEngagementWaiting(
      sessionId: 'x',
      revision: 1,
      startsAt: DateTime(2026, 12, 24, 9),
      serviceName: 'Yoga',
      practitionerName: 'Ana Vraie',
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The roster of one session of Ana's with one client on it, who also owes a course they gave up.
class _Roster implements SessionRosterPort {
  @override
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = false,
  }) async => [
    RosterDaySession(
      id: 'x',
      startsAt: DateTime(2026, 12, 24, 9),
      endsAt: DateTime(2026, 12, 24, 10),
      state: RosterSessionState.scheduled,
      service: 'Yoga',
      practitioner: 'Ana Vraie',
      capacity: 5,
      booked: 1,
      attended: 0,
      leaders: _led,
    ),
  ];

  @override
  Future<SessionRoster> roster(String workspaceId, String sessionId) async => SessionRoster(
    sessionId: sessionId,
    startsAt: DateTime(2026, 12, 24, 9),
    endsAt: DateTime(2026, 12, 24, 10),
    state: RosterSessionState.scheduled,
    service: 'Yoga',
    practitioner: 'Ana Vraie',
    capacity: 5,
    leaders: _led,
    places: const [
      RosterPlace(bookingId: 'b', memberId: 'm-cleo', person: 'Cleo Vraie', state: RosterPlaceState.booked),
    ],
    courseOwed: const [
      CourseOwed(
        bookingId: 'owed',
        memberId: 'm-cleo',
        person: 'Cleo Vraie',
        payment: PlacePayment(currency: 'EUR', openMinor: 9000, course: 'Breathwork'),
      ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The clients of the business: Cleo.
class _Clients implements SessionClientsPort {
  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async =>
      const [SessionClient(memberId: 'm-cleo', name: 'Cleo Vraie')];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The class directory with one class of Ana's.
class _Directory implements ClassDirectory {
  @override
  Future<ClassFeed> read(int offset, {String? booking}) async => ClassFeed(items: [
    ClassListing(
      id: 'c',
      workspace: 'ws',
      service: 'Yoga',
      start: DateTime(2026, 12, 24, 9),
      end: DateTime(2026, 12, 24, 10),
      capacity: 5,
      left: 2,
      teacher: 'Ana Vraie',
      leaders: _led,
    ),
  ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Rooms and practitioners a reader is refused.
class _Refused extends InMemorySessionResources {
  _Refused() : super(offered: (_, _) async => true);

  @override
  Future<List<SessionPractitioner>> practitioners(String workspaceId) async => throw StateError('refused');
}

/// The practitioners of the business.
InMemorySessionResources _resources() =>
    InMemorySessionResources(offered: (_, _) async => true, practitioners: {'ws': const [_ana, _ben], 'ws-1': const [_ana, _ben]});

/// The reads of the business, filmed, its practitioners in [resources].
ProviderContainer _filmed(InMemorySessionResources resources) => ProviderContainer.test(
  retry: (_, _) => null,
  overrides: [
    recordingSwitch(start: true).override,
    sessionResourceRepositoryProvider.overrideWithValue(resources),
    sessionBookingPortProvider.overrideWithValue(_Bookings()),
    appointmentPortProvider.overrideWithValue(_Appointments()),
    sessionEngagementPortProvider.overrideWithValue(_Waiting()),
    sessionRosterPortProvider.overrideWithValue(_Roster()),
    sessionClientsPortProvider.overrideWithValue(_Clients()),
    classDirectoryProvider.overrideWith((ref, _) => _Directory()),
    sessionTimetableRepositoryProvider.overrideWithValue(_Timetable()),
    workspaceContextProvider.overrideWith((ref) async => null),
  ],
);

/// What [provider] of [container] answers, listened to as a page does.
Future<T> _read<T>(ProviderContainer container, FutureProvider<T> provider) {
  container.listen(provider, (_, _) {});
  return container.read(provider.future);
}

void main() {
  final ana = recordingName('m-ana', 'Ana Vraie');
  final ben = recordingName('p-ben', 'Ben Vrai');
  final cleo = recordingName('m-cleo', 'Cleo Vraie');

  test('a practitioner has one invented name wherever a session names them, a member the one of the members', () async {
    final c = _filmed(_resources());

    final all = await _read(c, sessionPractitionersProvider('ws'));
    expect({for (final p in all) p.id: p.displayName}, {'p-ana': ana, 'p-ben': ben});
    expect(all.map((p) => p.publicLines).join(), isNot(contains('Ben')));
    final teachers = await _read(c, sessionTeachersProvider('ws'));
    expect({for (final e in teachers.entries) e.key: e.value.name}, {'p-ana': ana, 'p-ben': ben});
    final services = await _read(c, appointmentServicesProvider('ws'));
    expect(services.single.practitioners.map((p) => p.name), [ana, ben]);
    expect((await _read(c, sessionEngagementsWaitingProvider('ws'))).single.practitionerName, ana);
    expect((await c.read(classFeedReaderProvider('ws'))(0)).items.single.teacher, ana);
  });

  test('everybody who leads a class keeps their role and has their invented name on every page', () async {
    final c = _filmed(_resources());
    void invented(List<SessionLeader> leaders) =>
        expect([for (final l in leaders) (l.name, l.role)], [(ana, LeaderRole.teacher), (ben, LeaderRole.organiser)]);

    final entry = (await _read(c, sessionEntryLeadersProvider((workspaceId: 'ws', entryId: 'e', on: DateTime(2026, 12, 24)))))!;
    invented(entry.leaders);
    invented(entry.date!.leaders);
    expect((entry.maxLeaders, entry.date!.capacity, entry.date!.ownCapacity, entry.date!.booked), (4, 3, true, 2));
    invented((await _read(c, sessionRosterProvider((workspaceId: 'ws', sessionId: 'x')))).leaders);
    invented((await _read(c, rosterDayProvider((workspaceId: 'ws', day: DateTime(2026, 12, 24), mine: false)))).single.leaders);
    invented((await c.read(classFeedReaderProvider('ws'))(0)).items.single.leaders);
  });

  test('a client has the invented name of the members in a roster and in the search', () async {
    final c = _filmed(_resources());

    final roster = await _read(c, sessionRosterProvider((workspaceId: 'ws', sessionId: 'x')));
    expect((roster.practitioner, roster.places.single.person), (ana, cleo));
    final owed = roster.courseOwed.single;
    expect((owed.person, owed.memberId, owed.payment.openMinor), (cleo, 'm-cleo', 9000), reason: 'what is owed stays');
    expect((await _read(c, sessionClientSearchProvider((workspaceId: 'ws', query: 'cleo')))).single.name, cleo);
  });

  test('the own classes in Me name an invented teacher, and none of the true words stay when filming starts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final filming = recordingSwitch();
    final start = DateTime.utc(2026, 12, 24, 9);
    final mine = MySessionItem(
      id: 'b',
      workspaceId: 'ws',
      workspaceName: 'Pézenas',
      sessionId: 'x',
      serviceId: 'yoga',
      serviceName: 'Yoga',
      practitionerName: 'Ana Vraie',
      roomName: 'Studio',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
      state: SessionBookingState.booked,
      stateWire: SessionBookingState.booked.wire,
      canCheckIn: false,
    );
    final c = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        filming.override,
        sessionResourceRepositoryProvider.overrideWithValue(_resources()),
        sessionBookingPortProvider.overrideWithValue(_Bookings()),
        mySessionsSourcesProvider.overrideWith(
          (ref) async => const [PersonalSource(installationId: 'inst', workspaceIds: ['ws'])],
        ),
        mySessionsLimitsProvider.overrideWith(
          (ref) async =>
              const PersonalReadLimits(windowDays: 30, maxDays: 90, concurrency: 2, timeout: Duration(seconds: 5)),
        ),
        mySessionsRepositoryProvider.overrideWithValue(InMemoryMySessions(items: () => [mine], zoneOf: (_) => null)),
      ],
    );
    final window = mySessionsComposerProvider(HostQuery(from: start, to: start.add(const Duration(days: 1))));
    // what the page was given, one entry for each finished answer
    final shown = <List<String>>[];
    c.listen(window, (_, next) {
      if (next case AsyncData(:final value) when !next.isLoading) {
        shown.add([for (final e in value.visible) e.item.practitionerName]);
      }
    });
    await pumpEventQueue();
    expect(shown.last, ['Ana Vraie']);

    shown.clear();
    c.read(filming.filming.notifier).turn(on: true);
    await pumpEventQueue();
    expect(shown.last, [ana]);
    expect(shown.expand((names) => names), isNot(contains('Ana Vraie')));
  });

  test('a list of practitioners that is refused fails with its own error, and a class still names an invented teacher', () async {
    final c = _filmed(_Refused());

    await expectLater(_read(c, sessionPractitionersProvider('ws')), throwsStateError);
    expect((await c.read(classFeedReaderProvider('ws'))(0)).items.single.teacher, recordingName('p-ana', 'Ana Vraie'));
  });

  testWidgets('the page of the practitioners shows invented names, offers no sheet, and retires the true one', (tester) async {
    final resources = _resources();
    await pumpApp(
      tester,
      const SessionPractitionersScreen(),
      size: const Size(1200, 1600),
      overrides: [
        ...standardTestOverrides(sessionResources: resources),
        recordingSwitch(start: true).override,
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.sessions}),
      ],
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Vrai'), findsNothing);
    expect(find.text(ana), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('session-practitioner-open-p-ana')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('session-practitioner-name')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('session-practitioner-retire-p-ana')));
    await tester.pumpAndSettle();
    if (find.byKey(const ValueKey('end-role-confirm')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('end-role-confirm')));
    }
    await tester.pump(const Duration(milliseconds: 300));
    final kept = await resources.practitioners('ws-1');
    expect(kept.singleWhere((p) => p.id == 'p-ana'), isA<SessionPractitioner>()
        .having((p) => p.retired, 'retired', isTrue)
        .having((p) => p.displayName, 'displayName', 'Ana Vraie'));
  });
}
