// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the person's classes in Me's own list, through the real Me shell: under the place bookings of
// each tab, a class booked, waited for or offered on every host the account names, on its business's wall clock;
// equal booking ids on two installations stay two rows. A tap opens the class with what can be done about it; a place
// offered is taken on the row. Cancelling asks first, naming the class, the business and the time, and goes to the
// class's own host; a refusal is said where it was asked and Try again sends it again; a lost answer offers Send again
// with the same request. Past and Cancelled hold theirs; a host that failed says so with Try again, a host of an older
// release says nothing. #4951 -- each act names its class to a screen reader.
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/host_composition.dart' show HostDirection;
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/presentation/my_session_list_row.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

const _a = MyReservationsSource(installationId: 'inst-a', workspaceIds: ['ws-1'], hostedHere: true, labels: ['Pézenas']);
const _b = MyReservationsSource(installationId: 'inst-b', workspaceIds: ['ws-2'], labels: ['Studio Brighton']);

const _limits = MyReservationsLimits(windowDays: 7, maxDays: 60, concurrency: 4, timeout: Duration(seconds: 12));

/// No place bookings on any host: the list holds the classes only. With [more] the first host says that it has further ones.
class _NoPlaces implements MyReservationsRepository, MyReservationActions {
  _NoPlaces({this.more = false});

  final bool more;

  @override
  Future<MyReservationsLimits> limits() async => _limits;

  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async {
    final further = more && source == _a && query.after == null;
    return MyReservationsPage(
      source: source.installationId,
      items: const [],
      next: further ? MyReservationsCursor(afterStart: kTestNow, afterId: 'r') : null,
      hasMore: further,
    );
  }

  @override
  Future<MyReservationItem> view(MyReservationsSource source, MyReservationItem item) async => item;

  @override
  Future<String?> invoiceOf(MyReservationsSource source, MyReservationItem item) async => null;

  @override
  Future<void> cancel(MyReservationsSource source, MyReservationItem item) async {}

  @override
  Future<void> checkIn(MyReservationsSource source, MyReservationItem item) async {}
}

/// Each host's classes, or its failure.
class _Classes implements MySessionsRepository {
  _Classes(this.rows, {this.failures = const {}});

  final Map<String, List<MySessionItem>> rows;
  final Map<String, Exception> failures;

  @override
  Future<MySessionsPage> page(PersonalSource source, HostQuery query) async {
    if (failures[source.installationId] case final failure?) throw failure;
    return MySessionsPage(
      items: [
        for (final r in rows[source.installationId] ?? const <MySessionItem>[])
          if (r.startsAt.isBefore(query.to) && r.endsAt.isAfter(query.from)) r,
      ]..sort((x, y) => query.direction == HostDirection.ascending
          ? x.startsAt.compareTo(y.startsAt)
          : y.startsAt.compareTo(x.startsAt)),
      next: null,
      hasMore: false,
      zones: const {'ws-1': 'Europe/Paris', 'ws-2': 'Europe/London'},
    );
  }
}

/// A class's host: answers, refuses, or loses the answer.
class _Host implements SessionBookingPort {
  final calls = <String>[];
  final requestIds = <String>[];
  Exception? failure;

  @override
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId}) async {
    calls.add('cancel $workspaceId $bookingId');
    requestIds.add(requestId);
    if (failure case final e?) throw e;
    return SessionBookingAnswer(bookingId: bookingId, state: SessionBookingState.cancelled);
  }

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) async {
    calls.add('book $workspaceId $sessionId $memberId');
    return const SessionBookingAnswer(bookingId: 'b', state: SessionBookingState.booked);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MySessionItem _class(
  String id,
  SessionBookingState state, {
  String ws = 'ws-1',
  String business = 'Pézenas',
  int inHours = 26,
  int? position,
  DateTime? offeredUntil,
}) => MySessionItem(
  id: id,
  workspaceId: ws,
  workspaceName: business,
  sessionId: 'session-$id',
  serviceId: 'service-yoga',
  serviceName: 'Yoga Flow',
  practitionerName: 'Inès Morel',
  roomName: 'Studio Lumière',
  startsAt: kTestNow.add(Duration(hours: inHours)),
  endsAt: kTestNow.add(Duration(hours: inHours + 1)),
  state: state,
  stateWire: state.wire,
  canCheckIn: false,
  memberId: 'member-1',
  waitingPosition: position,
  offeredUntil: offeredUntil,
  cancelDeadline: kTestNow.add(Duration(hours: inHours - 12)),
);

Finder _key(String key) => find.byKey(ValueKey(key));

Future<(_Host, List<String>)> _pump(WidgetTester tester, _Classes classes, {bool morePlaces = false}) async {
  final host = _Host();
  final hosts = <String>[];
  final places = _NoPlaces(more: morePlaces);
  final router = await pumpMeApp(
    tester,
    workspace: twoSpaces(),
    size: const Size(420, 2600),
    extraOverrides: <Override>[
      personalShellEnabledProvider.overrideWithValue(true),
      myReservationsRepositoryProvider.overrideWithValue(places),
      myReservationActionsProvider.overrideWithValue(places),
      myReservationsSourcesProvider.overrideWith((ref) async => const [_a, _b]),
      mySessionsSourcesProvider.overrideWith((ref) async => const <PersonalSource>[_a, _b]),
      mySessionsLimitsProvider.overrideWith((ref) async => _limits),
      mySessionsRepositoryProvider.overrideWithValue(classes),
      mySessionBookingPortProvider.overrideWith((ref, source) {
        hosts.add(source.installationId);
        return host;
      }),
    ],
  );
  await goTo(tester, router, '/me/data?view=reservations');
  return (host, hosts);
}

/// Taps [key] and lets the list settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Where the person stands in the class [id], as its row says it.
String? _stands(WidgetTester tester, String id) => tester
    .widget<Text>(find.descendant(of: _key('my-session-state-$id'), matching: find.byType(Text)))
    .data;

void main() {
  testWidgets('Upcoming holds the classes of both hosts, equal ids apart, each act named; cancelling asks first and '
      'goes to the class\'s own host', (tester) async {
    final semantics = tester.ensureSemantics();
    final (host, hosts) = await _pump(
      tester,
      _Classes({
        'inst-a': [
          _class('b1', SessionBookingState.booked),
          _class('w1', SessionBookingState.waiting, inHours: 50, position: 2),
        ],
        'inst-b': [
          _class('b1', SessionBookingState.booked, ws: 'ws-2', business: 'Studio Brighton', inHours: 74),
          _class('o1', SessionBookingState.offered, ws: 'ws-2', business: 'Studio Brighton', inHours: 98,
              offeredUntil: kTestNow.add(const Duration(hours: 3))),
        ],
      }),
    );
    expect(_key('my-sessions-list'), findsOneWidget);
    expect(_key('my-reservations-empty'), findsNothing, reason: 'the list is not empty: it holds classes');
    expect(_key('my-session-card-inst-a-b1'), findsOneWidget);
    expect(_key('my-session-card-inst-b-b1'), findsOneWidget, reason: 'equal ids on two installations are two rows');
    expect(_stands(tester, 'inst-a-w1'), 'On the waiting list, number 2');
    expect(tester.widget<Text>(_key('my-session-cancel-by-inst-a-b1')).data, startsWith('Free cancellation until'));
    expect(_key('my-session-take-inst-b-o1'), findsOneWidget, reason: 'a place offered is taken on the row');

    final take = tester.getSemantics(_key('my-session-take-inst-b-o1')).label;
    final labels = <String>[];
    for (final (id, act) in const [
      ('inst-a-b1', 'cancel'),
      ('inst-b-b1', 'cancel'),
      ('inst-a-w1', 'giveUp'),
      ('inst-b-o1', 'giveUp'),
    ]) {
      await _tap(tester, 'my-session-card-$id');
      labels.add(tester.getSemantics(_key('my-session-$act-$id')).label);
      if (act == 'giveUp') {
        expect(_key('my-session-cancel-$id'), findsNothing, reason: 'a waiting place is given up, not cancelled');
      }
      await _tap(tester, 'my-session-sheet-close');
    }
    labels.add(take);
    expect(labels.toSet(), hasLength(labels.length), reason: 'every act names its own class');
    expect(labels[0], allOf(startsWith('Cancel booking: Yoga Flow, '), contains('Inès Morel'), endsWith('Pézenas')));
    expect(labels[1], endsWith('Studio Brighton'));
    semantics.dispose();

    await _tap(tester, 'my-session-card-inst-b-b1');
    await _tap(tester, 'my-session-cancel-inst-b-b1');
    expect(find.byType(MySessionQuestion), findsOneWidget);
    final question = tester.widget<Text>(_key('my-session-question')).data!;
    expect(question, allOf(contains('Yoga Flow'), contains('Studio Brighton')));
    expect(host.calls, isEmpty, reason: 'nothing is cancelled before the person says so');
    await _tap(tester, 'my-session-confirm');
    expect(host.calls, ['cancel ws-2 b1']);
    expect(hosts.toSet(), {'inst-b'}, reason: 'the act goes to the host the class was read from');
    expect(find.text('Cancelled in time.'), findsOneWidget);
    expect(_key('my-session-sheet'), findsNothing, reason: 'done: the class is put away');
  });

  testWidgets('a refusal is said where it was asked and Try again sends it; a lost answer is sent again with its request',
      (tester) async {
    final (host, _) = await _pump(tester, _Classes({'inst-a': [_class('b1', SessionBookingState.booked)]}));
    host.failure = const PostgrestException(message: 'refused', code: DkCode.dko14, details: '{"reason": "not_from_me"}');
    await _tap(tester, 'my-session-card-inst-a-b1');
    await _tap(tester, 'my-session-cancel-inst-a-b1');
    await _tap(tester, 'my-session-confirm');
    expect(find.descendant(of: _key('my-session-sheet'), matching: _key('my-session-failed-inst-a-b1')), findsOneWidget);
    expect(find.text('Cancelled in time.'), findsNothing);

    host.failure = const SocketException('connection reset');
    final retry = find.descendant(of: _key('my-session-failed-inst-a-b1'), matching: find.byType(TextButton));
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('Send again'), findsOneWidget, reason: 'a lost answer is safe to send again');

    host.failure = null;
    await tester.tap(find.text('Send again'));
    await tester.pumpAndSettle();
    expect(host.requestIds[2], host.requestIds[1], reason: 'the lost request is sent again, never a second one');
    expect(find.text('Cancelled in time.'), findsOneWidget);
  });

  testWidgets('Past and Cancelled hold theirs; a failed host says so with Try again, an older one says nothing',
      (tester) async {
    await _pump(
      tester,
      _Classes(
        {
          'inst-a': [
            _class('gone', SessionBookingState.cancelled),
            _class('came', SessionBookingState.attended, inHours: -30),
          ],
        },
        failures: {'inst-b': const HostReadRefused(HostReadFailure.unsupported)},
      ),
    );
    expect(_key('my-session-card-inst-a-gone'), findsNothing, reason: 'a cancelled class is not upcoming');
    expect(_key('my-sessions-failed-inst-b'), findsNothing, reason: 'a host of an older release is not a failure');
    expect(_key('my-reservations-empty'), findsOneWidget, reason: 'neither places nor classes in Upcoming');

    await _tap(tester, 'my-reservations-tab-cancelled');
    expect(_stands(tester, 'inst-a-gone'), 'Cancelled');
    await _tap(tester, 'my-session-card-inst-a-gone');
    expect(_key('my-session-sheet'), findsOneWidget);
    expect(_key('my-session-cancel-inst-a-gone'), findsNothing);
    await _tap(tester, 'my-session-sheet-close');

    await _tap(tester, 'my-reservations-tab-past');
    expect(_stands(tester, 'inst-a-came'), 'Attended');
  });

  testWidgets('further places are asked for above the classes: what comes stands where it was asked', (tester) async {
    await _pump(
      tester,
      _Classes({
        'inst-a': [_class('b', SessionBookingState.booked)],
      }),
      morePlaces: true,
    );
    final more = _key('my-reservations-load-more');
    expect(more, findsOneWidget);
    expect(tester.getRect(more).bottom, lessThanOrEqualTo(tester.getRect(_key('my-sessions-list')).top));
    await _tap(tester, 'my-reservations-load-more');
    expect(more, findsNothing);
    expect(_key('my-sessions-list'), findsOneWidget);
  });

  testWidgets('a host whose classes could not be read says so beside the others, with Try again', (tester) async {
    await _pump(
      tester,
      _Classes(
        {'inst-a': [_class('b1', SessionBookingState.booked)]},
        failures: {'inst-b': const HostReadRefused(HostReadFailure.hostUnavailable)},
      ),
    );
    expect(_key('my-session-card-inst-a-b1'), findsOneWidget);
    expect(_key('my-sessions-failed-inst-b'), findsOneWidget);
    expect(find.text('The classes of Studio Brighton could not be read.'), findsOneWidget);
  });
}
