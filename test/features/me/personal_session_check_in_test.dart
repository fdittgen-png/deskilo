// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- a person checks themselves in to their own class from Up next, on the host the class was read from: while
// that host opens the check-in the one filled action is Check in and it checks in there; a refusal is said in the
// sessions' words; an answer that never came is said as safe to send again, and the next tap resends the same request;
// outside the window the action is Details.
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/host_read.dart' show PersonalSource;
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/data/in_memory_my_sessions.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _a = MyReservationsSource(installationId: 'inst-a', workspaceIds: ['ws-1'], hostedHere: true, labels: ['Pézenas']);

const _limits = MyReservationsLimits(windowDays: 7, maxDays: 60, concurrency: 4, timeout: Duration(seconds: 12));

/// The place bookings of the host; with none, Next up is the class.
class _Places implements MyReservationsRepository, MyReservationActions {
  _Places(this.items);

  final List<MyReservationItem> items;

  @override
  Future<MyReservationsLimits> limits() async => _limits;

  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async =>
      MyReservationsPage(source: source.installationId, items: items, next: null, hasMore: false);

  @override
  Future<MyReservationItem> view(MyReservationsSource source, MyReservationItem item) async => item;

  @override
  Future<String?> invoiceOf(MyReservationsSource source, MyReservationItem item) async => null;

  @override
  Future<void> cancel(MyReservationsSource source, MyReservationItem item) async {}

  @override
  Future<void> checkIn(MyReservationsSource source, MyReservationItem item) async {}
}

/// The class's host: answers the check-in, refuses it, or loses the answer.
class _Host implements SessionBookingPort {
  final calls = <String>[];
  final requestIds = <String>[];
  Exception? failure;

  @override
  Future<SessionBookingAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) async {
    calls.add('$workspaceId $bookingId');
    requestIds.add(requestId);
    if (failure case final e?) throw e;
    return SessionBookingAnswer(bookingId: bookingId, state: SessionBookingState.attended);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A desk held from now for two hours.
final _desk = MyReservationItem(
  id: 'desk-now',
  workspaceId: 'ws-1',
  workspaceName: 'Pézenas',
  placeKind: MyReservationPlaceKind.desk,
  placeId: 'desk-1',
  placeLabel: 'Desk 1',
  startsAt: kTestNow,
  endsAt: kTestNow.add(const Duration(hours: 2)),
  status: ReservationStatus.reserved,
  checkedInAt: null,
  checkedOutAt: null,
);

MySessionItem _class({required bool open, List<SessionLeader> leaders = const [], int begins = 10}) => MySessionItem(
  id: 'booking-yoga',
  workspaceId: 'ws-1',
  workspaceName: 'Pézenas',
  sessionId: 'session-yoga',
  serviceId: 'service-yoga',
  serviceName: 'Yoga Flow',
  practitionerName: 'Inès Morel',
  roomName: 'Studio Lumière',
  startsAt: kTestNow.add(Duration(minutes: begins)),
  endsAt: kTestNow.add(Duration(minutes: begins + 60)),
  state: SessionBookingState.booked,
  stateWire: 'booked',
  canCheckIn: open,
  memberId: 'member-1',
  leaders: leaders,
);

Finder _key(String key) => find.byKey(ValueKey(key));

Future<(_Host, List<String>)> _pump(
  WidgetTester tester, {
  bool open = true,
  List<SessionLeader> leaders = const [],
  List<MyReservationItem> desks = const [],
  int begins = 10,
}) async {
  final host = _Host();
  final hosts = <String>[];
  final places = _Places(desks);
  final router = await pumpMeApp(
    tester,
    workspace: twoSpaces(),
    size: const Size(420, 2600),
    extraOverrides: <Override>[
      personalShellEnabledProvider.overrideWithValue(true),
      myReservationsRepositoryProvider.overrideWithValue(places),
      myReservationActionsProvider.overrideWithValue(places),
      myReservationsSourcesProvider.overrideWith((ref) async => const [_a]),
      mySessionsSourcesProvider.overrideWith((ref) async => const <PersonalSource>[_a]),
      mySessionsLimitsProvider.overrideWith((ref) async => _limits),
      mySessionsRepositoryProvider.overrideWithValue(
        InMemoryMySessions(items: () => [_class(open: open, leaders: leaders, begins: begins)], zoneOf: (_) => null),
      ),
      mySessionBookingPortProvider.overrideWith((ref, source) {
        hosts.add(source.installationId);
        return host;
      }),
    ],
  );
  await goTo(tester, router, '/me');
  return (host, hosts);
}

Future<void> _tapAction(WidgetTester tester) async {
  await tapIn(tester, 'me-home-list', _key('me-overview-next-action'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Next up names the one who leads a class', (tester) async {
    await _pump(tester);
    expect(find.textContaining(' · Inès Morel · '), findsOneWidget);
  });

  testWidgets('Next up names the three who lead a class', (tester) async {
    await _pump(tester, leaders: const [
      SessionLeader('p-ines', name: 'Inès Morel'),
      SessionLeader('p-tom', name: 'Tom'),
      SessionLeader('p-zoe', role: LeaderRole.organiser, name: 'Zoé'),
    ]);
    expect(find.textContaining(' · Inès Morel, Tom and Zoé · '), findsOneWidget);
  });

  testWidgets('inside the window the class offers Check in, and it checks in on its own host', (tester) async {
    final (host, hosts) = await _pump(tester);
    expect(find.descendant(of: _key('me-overview-next-action'), matching: find.text('Check in')), findsOneWidget);
    expect(_key('me-overview-next-details'), findsOneWidget);
    await _tapAction(tester);
    expect(host.calls, ['ws-1 booking-yoga']);
    expect(hosts.toSet(), {'inst-a'});
    expect(find.text('Checked in.'), findsOneWidget);
  });

  testWidgets('a class that has begun says "In progress" and offers Check in', (tester) async {
    await _pump(tester, begins: -5);
    expect(find.text('In progress'), findsOneWidget);
    expect(find.text('Checked in'), findsNothing);
    expect(find.descendant(of: _key('me-overview-next-action'), matching: find.text('Check in')), findsOneWidget);
  });

  testWidgets('a class can be checked in to while a desk of the same hour is next', (tester) async {
    final (host, _) = await _pump(tester, desks: [_desk]);
    expect(find.text('Desk 1'), findsOneWidget, reason: 'the desk comes first');
    await tapIn(tester, 'me-home-list', _key('me-overview-next-action-booking-yoga'));
    await tester.pumpAndSettle();
    expect(host.calls, ['ws-1 booking-yoga']);
    expect(find.text('Checked in.'), findsOneWidget);
  });

  testWidgets('a refusal is said in the sessions\' words', (tester) async {
    final (host, _) = await _pump(tester);
    host.failure = const PostgrestException(message: 'refused', code: DkCode.dko14, details: '{"reason": "not_from_me"}');
    await _tapAction(tester);
    expect(find.text('Checking in from the app is not open for this session.'), findsOneWidget);
    expect(find.text('Checked in.'), findsNothing);
  });

  testWidgets('a lost answer is said as safe to send again, and the next tap resends the same request', (tester) async {
    final (host, _) = await _pump(tester);
    host.failure = const SocketException('connection reset');
    await _tapAction(tester);
    expect(find.textContaining('Sending it again is safe'), findsOneWidget);
    host.failure = null;
    // the first message leaves before the next one shows (snack bars queue)
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await _tapAction(tester);
    expect(host.requestIds, hasLength(2));
    expect(host.requestIds.toSet(), hasLength(1), reason: 'the same request, never a second check-in');
    expect(find.text('Checked in.'), findsOneWidget);
  });

  testWidgets('outside the window the action is Details and nothing is checked in', (tester) async {
    final (host, _) = await _pump(tester, open: false);
    expect(find.descendant(of: _key('me-overview-next-action'), matching: find.text('Check in')), findsNothing);
    expect(_key('me-overview-next-details'), findsNothing);
    expect(host.calls, isEmpty);
  });
}
