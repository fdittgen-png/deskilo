// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A client added to a class from its roster: what the sheet says before the tap (booked, checked in as well, waiting,
// nothing possible), what pays, the check-in that opened meanwhile, a read that failed and an answer that was lost.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_client_booking.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_payments.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/client_booking.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/session_add_client_sheet.dart';
import 'package:deskilo/features/sessions/providers/client_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart' show sessionClientsPortProvider;
import 'package:deskilo/features/sessions/providers/session_course_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import 'course_screen_kit.dart';

const _yin = 'yin';
const _phone = Size(390, 844);
const _tablet = Size(768, 1024);
const _wide = Size(1440, 900);
const _week = Duration(days: 7);

/// Finds Camille by name.
class _Clients implements SessionClientsPort {
  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async =>
      const [SessionClient(memberId: 'camille', name: 'Camille Roux')];

  @override
  Future<List<AppointmentService>> options(String workspaceId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The desk in memory, whose reads and answers a test can hold back: [placeGate] keeps a read waiting, [placeFails]
/// refuses it, [losesFirst] books and loses the first answer, [payer] and [staysOpen] change what pays.
class _Desk implements ClientBookingPort {
  _Desk(this._inner);

  final InMemoryClientBooking _inner;
  Completer<void>? placeGate;
  bool placeFails = false;
  bool losesFirst = false;
  ClientPayer? payer;
  bool? staysOpen;

  /// The request ids of the bookings sent.
  final ids = <String>[];

  @override
  Future<ClientBookingOptions> options(String workspaceId) => _inner.options(workspaceId);

  @override
  Future<ClientPlace> place(String workspaceId, {required String sessionId, String? memberId}) async {
    await placeGate?.future;
    if (placeFails) throw StateError('unread');
    final p = await _inner.place(workspaceId, sessionId: sessionId, memberId: memberId);
    return ClientPlace(
      startsAt: p.startsAt,
      checkInOpensAt: p.checkInOpensAt,
      checkInOpen: p.checkInOpen,
      full: p.full,
      waitingList: p.waitingList,
      booked: p.booked,
      price: p.price,
      paysWith: payer ?? p.paysWith,
      staysOpen: staysOpen ?? p.staysOpen,
    );
  }

  @override
  Future<ClientBookingAnswer> book(String workspaceId,
      {required String requestId, required String sessionId, required ClientChoice client}) async {
    ids.add(requestId);
    final answer = await _inner.book(workspaceId, requestId: requestId, sessionId: sessionId, client: client);
    if (losesFirst && ids.length == 1) throw TimeoutException('operation timed out');
    return answer;
  }
}

/// The stage of a test: its clock, its roster, and the desk over it.
class _Stage {
  _Stage(this.now);

  DateTime now;
  late final InMemorySessionRoster roster;
  late final _Desk desk;

  List<RosterPlace> get places => roster.sessionOf(_yin)!.places;
}

/// The roster of a Yin class at 18.00 that starts [ahead] from now; the check-in opens 30 minutes before. [passes] are
/// the classes Camille has left.
Future<_Stage> _pump(
  WidgetTester tester, {
  Size size = _phone,
  Duration ahead = _week,
  int capacity = 12,
  bool waitingList = true,
  int price = 1800,
  int passes = 0,
  Set<WorkspacePermission>? held,
  FakeCourses? courses,
  List<RosterWaiting> waiting = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = _Stage(kTestNow);
  final starts = kTestNow.add(ahead);
  s.roster = InMemorySessionRoster(
    sessions: [
      SessionRoster(
        sessionId: _yin,
        startsAt: starts,
        endsAt: starts.add(const Duration(hours: 1)),
        state: RosterSessionState.scheduled,
        service: 'Yin yoga',
        practitioner: 'Ana',
        capacity: capacity,
        places: const [],
        waiting: waiting,
      ),
    ],
    mine: const {_yin},
    now: () => s.now,
    payments: InMemoryPlacePayments(currency: 'EUR', prices: {_yin: price}, passes: {'camille': passes}),
  )..checkInOpens = const Duration(minutes: 30);
  s.desk = _Desk(InMemoryClientBooking(s.roster, waitingList: waitingList, vatPercent: 20, passName: 'Pass'));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: s.roster),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        sessionClientsPortProvider.overrideWithValue(_Clients()),
        clientBookingPortProvider.overrideWithValue(s.desk),
        if (held != null) myPermissionsProvider.overrideWithValue(held),
        if (courses != null) sessionCoursePortProvider.overrideWithValue(courses),
      ],
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRosterOf(_yin)));
  await _settle(tester);
  return s;
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets reads answer and transitions end.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

/// Opens the sheet and chooses Camille.
Future<void> _choose(WidgetTester tester) async {
  await _tap(tester, _key('roster-add-client'));
  await tester.enterText(find.widgetWithText(TextField, "Client's name"), 'cam');
  await tester.pump(const Duration(milliseconds: 400));
  await _settle(tester);
  await _tap(tester, _key('client-camille'));
}

/// The line [key] of the sheet; null when it is not there.
String? _line(WidgetTester tester, String key) => tester.any(_key(key)) ? tester.widget<Text>(_key(key)).data : null;

String? _now(WidgetTester tester) => _line(tester, 'add-client-now');
String? _pays(WidgetTester tester) => _line(tester, 'add-client-pays');
final _submit = _key('add-client-submit');

void main() {
  for (final size in const [_phone, _tablet, _wide]) {
    testWidgets('at ${size.width.toInt()}: a class of next week books the client without checking in', (tester) async {
      final s = await _pump(tester, size: size, passes: 9);
      expect(find.text('Add a client'), findsOneWidget, reason: 'one button on the class');
      await _choose(tester);
      expect(_now(tester), matches(RegExp(r'^Books Camille Roux for \w{3}, \w{3} \d+, \d')));
      expect(_pays(tester), 'Pays with: Pass · 9 left');
      await _tap(tester, _submit);
      expect(find.text('Camille Roux is booked.'), findsOneWidget);
      expect(_key('add-client-check-in'), findsNothing);
      expect(s.places.single.state, RosterPlaceState.booked);
      expect(_key('roster-place-${s.places.single.bookingId}'), findsOneWidget, reason: 'the roster is read again');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a date of a course: the client is booked into the whole course, or added to this date alone', (tester) async {
    final courses = FakeCourses(testCourse(first: _yin), const [
      CourseBooked(enrolmentId: 'e1', sessions: 6, currency: 'GBP'),
    ]);
    final s = await _pump(tester, courses: courses);
    await _choose(tester);
    expect(_submit, findsOneWidget, reason: 'one evening alone stays possible');
    await _tap(tester, _key('add-client-course'));
    expect(_line(tester, 'course-for'), 'For Camille Roux');
    await _tap(tester, _key('course-submit'));
    expect((courses.booked.single.member, courses.booked.single.minor), ('camille', 9000));
    expect(_submit, findsNothing, reason: 'nothing is left to add');
    expect(s.places, isEmpty);
  });

  testWidgets('with the check-in open it books and checks in now', (tester) async {
    final s = await _pump(tester, ahead: const Duration(minutes: 10));
    await _choose(tester);
    expect(_now(tester), 'Books and checks in now');
    expect(_pays(tester), 'Nothing pays yet · €18.00 incl. VAT 20% open');
    await _tap(tester, _submit);
    expect(find.text('Camille Roux is added and checked in.'), findsOneWidget);
    expect(s.places.single.state, RosterPlaceState.attended);
    expect(s.desk.ids, isEmpty);
  });

  testWidgets('a payer without a number shows its name only', (tester) async {
    final s = await _pump(tester);
    s.desk.payer = const ClientPayer(name: 'Membership');
    await _choose(tester);
    expect(_pays(tester), 'Pays with: Membership');
  });

  testWidgets('a free class says nothing of paying', (tester) async {
    await _pump(tester, price: 0);
    await _choose(tester);
    expect(_now(tester), startsWith('Books Camille Roux'));
    expect(_pays(tester), isNull);
  });

  testWidgets('nothing pays and the place may not stay open: it is said, and there is no button', (tester) async {
    final s = await _pump(tester);
    s.desk.staysOpen = false;
    await _choose(tester);
    expect(_now(tester), 'Nothing pays for this class: Camille Roux cannot be booked without a pass.');
    expect(_submit, findsNothing);
  });

  testWidgets('the place that a full class holds for the client is given to them, and to nobody who still waits (#5759)', (tester) async {
    RosterWaiting camille({int? position, DateTime? until}) =>
        RosterWaiting(bookingId: 'w1', memberId: 'camille', person: 'Camille Roux', position: position, offeredUntil: until);
    final s = await _pump(tester, capacity: 0, waiting: [camille(until: kTestNow.add(const Duration(minutes: 30)))]);
    await _choose(tester);
    expect(_now(tester), startsWith('Books Camille Roux for'));
    await _tap(tester, _submit);
    expect(find.text('Camille Roux is booked.'), findsOneWidget);
    expect(s.places.single.person, 'Camille Roux');
  });

  testWidgets('who still waits for a place of a full class is not given one (#5759)', (tester) async {
    await _pump(tester, capacity: 0, waiting: const [
      RosterWaiting(bookingId: 'w1', memberId: 'camille', person: 'Camille Roux', position: 1),
    ]);
    await _choose(tester);
    expect(_now(tester), 'The class is full: Camille Roux goes on the waiting list');
  });

  testWidgets('a full class puts the client on its waiting list, and says the position', (tester) async {
    await _pump(tester, capacity: 0);
    await _choose(tester);
    expect(_now(tester), 'The class is full: Camille Roux goes on the waiting list');
    expect(find.text('Add to the waiting list'), findsOneWidget);
    await _tap(tester, _submit);
    expect(find.text('Camille Roux is on the waiting list, position: 1'), findsOneWidget);
    await _choose(tester);
    expect(_now(tester), 'Camille Roux is on the waiting list of this class.');
    expect(_submit, findsNothing);
  });

  testWidgets('a full class without a waiting list has no button', (tester) async {
    await _pump(tester, capacity: 0, waitingList: false);
    await _choose(tester);
    expect(_now(tester), 'The class is full.');
    expect(_submit, findsNothing);
  });

  testWidgets('somebody booked already has a place, and there is no button', (tester) async {
    final s = await _pump(tester);
    s.roster.bookPlace(_yin, bookingId: 'b', memberId: 'camille', person: 'Camille Roux');
    await _choose(tester);
    expect(_now(tester), 'Camille Roux has a place in this class already.');
    expect(_submit, findsNothing);
  });

  testWidgets('while the place is read a grey line stands and the submit waits', (tester) async {
    final s = await _pump(tester);
    final gate = s.desk.placeGate = Completer<void>();
    await _choose(tester);
    expect(_key('add-client-reading'), findsOneWidget);
    expect(tester.widget<FilledButton>(_submit).onPressed, isNull);
    gate.complete();
    await _settle(tester);
    expect(_key('add-client-reading'), findsNothing);
    expect(tester.widget<FilledButton>(_submit).onPressed, isNotNull);
  });

  testWidgets('a place that cannot be read says so, never a price, and Try again reads it', (tester) async {
    final s = await _pump(tester);
    s.desk.placeFails = true;
    await _choose(tester);
    expect(_key('add-client-retry'), findsOneWidget);
    expect((_now(tester), _pays(tester)), (null, null));
    expect(find.textContaining('€0'), findsNothing);
    expect(tester.widget<FilledButton>(_submit).onPressed, isNull);
    s.desk.placeFails = false;
    await _tap(tester, find.text('Try again'));
    expect(_now(tester), startsWith('Books Camille Roux'));
  });

  testWidgets('the check-in opened while the sheet stood open: booked, and Check in checks in', (tester) async {
    final s = await _pump(tester, ahead: const Duration(hours: 1));
    await _choose(tester);
    s.now = kTestNow.add(const Duration(minutes: 40));
    await _tap(tester, _submit);
    expect(find.text('Camille Roux is booked.'), findsOneWidget);
    expect(s.places.single.state, RosterPlaceState.booked);
    await _tap(tester, _key('add-client-check-in'));
    expect(s.places.single.state, RosterPlaceState.attended);
  });

  testWidgets('a walk-in refused as too early keeps the choice and says what the sheet does now', (tester) async {
    final s = await _pump(tester, ahead: const Duration(minutes: 10));
    await _choose(tester);
    expect(_now(tester), 'Books and checks in now');
    s.now = kTestNow.subtract(const Duration(hours: 2));
    await _tap(tester, _submit);
    expect(s.places, isEmpty);
    expect(find.text('Client: Camille Roux'), findsOneWidget);
    expect(_now(tester), startsWith('Books Camille Roux for'));
    await _tap(tester, _submit);
    expect(s.places.single.state, RosterPlaceState.booked);
  });

  testWidgets('a lost answer is sent again with the same request: one booking', (tester) async {
    final s = await _pump(tester);
    s.desk.losesFirst = true;
    await _choose(tester);
    await _tap(tester, _submit);
    expect(_key('form-sheet-error'), findsOneWidget);
    await _tap(tester, _submit);
    expect(find.text('Camille Roux is booked.'), findsOneWidget);
    expect((s.desk.ids.length, s.desk.ids.toSet().length, s.places.length), (2, 1, 1));
  });

  testWidgets('a new client is named and booked', (tester) async {
    final s = await _pump(tester);
    await _tap(tester, _key('roster-add-client'));
    await _tap(tester, _key('client-new'));
    expect(_now(tester), startsWith('Books the new client for'));
    await tester.enterText(find.widgetWithText(TextField, 'First name'), 'Anna');
    await _settle(tester);
    expect(_now(tester), startsWith('Books Anna for'));
    await _tap(tester, _submit);
    expect(s.places.single.person, 'Anna');
  });

  testWidgets('whoever only checks in is told when somebody can be added', (tester) async {
    await _pump(tester, held: {WorkspacePermission.viewRoster, WorkspacePermission.checkInSessions});
    await _choose(tester);
    expect(_now(tester), startsWith('You can add somebody once the check-in opens: '));
    expect(_submit, findsNothing);
  });

  testWidgets('the sheet says whether somebody was added: yes after a booking, no when it is left', (tester) async {
    await _pump(tester);
    final context = tester.element(_key('roster-add-client'));
    bool? added;
    unawaited(showAddClientSheet(context, workspaceId: 'ws-1', sessionId: _yin).then((v) => added = v));
    await _settle(tester);
    Navigator.of(tester.element(_key('client-new'))).pop();
    await _settle(tester);
    expect(added, isFalse);
    unawaited(showAddClientSheet(context, workspaceId: 'ws-1', sessionId: _yin).then((v) => added = v));
    await _settle(tester);
    await _tap(tester, _key('client-new'));
    await tester.enterText(find.widgetWithText(TextField, 'First name'), 'Anna');
    await _settle(tester);
    await _tap(tester, _submit);
    expect(added, isTrue);
  });
}
