// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk books a client into a class: the rules in memory, the server's answers as they are read, and the request id
// kept after a lost answer.
import 'dart:async' show TimeoutException;

import 'package:deskilo/features/sessions/application/client_booking_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_client_booking.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_payments.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/client_booking.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart' show SessionBookingState;
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _now = DateTime.utc(2026, 12, 17, 9);
const _camille = ExistingClient(SessionClient(memberId: 'camille', name: 'Camille Roux'));
const _noe = NewClient(NewClientName(firstName: 'Noe', lastName: 'Lind'));

void main() {
  late DateTime now;
  late List<SessionClient> made;
  late InMemorySessionRoster roster;

  InMemoryClientBooking desk({int capacity = 2, bool waitingList = true}) {
    final starts = _now.add(const Duration(days: 7));
    roster = InMemorySessionRoster(
      sessions: [
        SessionRoster(
          sessionId: 'yin',
          startsAt: starts,
          endsAt: starts.add(const Duration(hours: 1)),
          state: RosterSessionState.scheduled,
          service: 'Yin yoga',
          practitioner: 'Ana',
          capacity: capacity,
          places: const [],
        ),
      ],
      mine: const {},
      now: () => now,
      payments: InMemoryPlacePayments(currency: 'EUR', prices: const {'yin': 1800}, passes: const {'camille': 9}),
    )
      ..checkInOpens = const Duration(minutes: 30)
      ..onClientMade = made.add;
    return InMemoryClientBooking(roster, waitingList: waitingList, vatPercent: 20, passName: 'Pass 10');
  }

  setUp(() {
    now = _now;
    made = [];
  });

  test('a class of next week books the client without checking in; the pass is named with what was left', () async {
    final port = desk();
    final place = await port.place('ws', sessionId: 'yin', memberId: 'camille');
    expect((place.checkInOpen, place.paysWith?.name, place.paysWith?.left), (false, 'Pass 10', 9));
    final a = await port.book('ws', requestId: 'r1', sessionId: 'yin', client: _camille);
    expect((a.state, a.checkInOpen, a.already), (SessionBookingState.booked, false, false));
    final booked = roster.sessionOf('yin')!.places.single;
    expect((booked.state, booked.payment?.paidBy?.left), (RosterPlaceState.booked, 8));
  });

  test('nothing pays for a new client: the price stays open, and the client made is told', () async {
    final port = desk();
    final place = await port.place('ws', sessionId: 'yin');
    expect((place.paysWith, place.price?.priceMinor, place.price?.vatPercent, place.staysOpen), (null, 1800, 20, true));
    await port.book('ws', requestId: 'r1', sessionId: 'yin', client: _noe);
    expect(made.single.name, 'Noe Lind');
    expect(roster.sessionOf('yin')!.places.single.payment?.openMinor, 1800);
  });

  test('a full class: the waiting list with the position, or a refusal that leaves nobody behind', () async {
    final port = desk(capacity: 0);
    final a = await port.book('ws', requestId: 'r1', sessionId: 'yin', client: _camille);
    expect((a.state, a.waitingPosition), (SessionBookingState.waiting, 1));
    expect((await port.place('ws', sessionId: 'yin', memberId: 'camille')).booked, SessionBookingState.waiting);
    final closed = desk(capacity: 0, waitingList: false);
    await expectLater(
      closed.book('ws', requestId: 'r2', sessionId: 'yin', client: _noe),
      throwsA(isA<PostgrestException>()),
    );
    expect(made, isEmpty);
  });

  test('somebody booked already keeps the place and nothing is written', () async {
    final port = desk();
    final first = await port.book('ws', requestId: 'r1', sessionId: 'yin', client: _camille);
    final again = await port.book('ws', requestId: 'r2', sessionId: 'yin', client: _camille);
    expect((again.already, again.bookingId), (true, first.bookingId));
    expect(roster.sessionOf('yin')!.places, hasLength(1));
  });

  test('a walk-in too early is refused with the time the check-in opens, and books nobody', () async {
    desk();
    await expectLater(
      roster.walkIn('ws', requestId: 'w1', sessionId: 'yin', client: _camille),
      throwsA(isA<PostgrestException>().having(
          (e) => '${e.details}', 'details', allOf(contains('too_early'), contains('2026-12-24T08:30:00')))),
    );
    expect(roster.sessionOf('yin')!.places, isEmpty);
    now = _now.add(const Duration(days: 7, minutes: -30));
    await roster.walkIn('ws', requestId: 'w2', sessionId: 'yin', client: _camille);
    expect(roster.sessionOf('yin')!.places.single.state, RosterPlaceState.attended);
  });

  test('a lost answer sent again keeps its request id: one booking', () async {
    final port = _LosesFirst(desk());
    final commands = ClientBookingCommands(port, isLost: (e) => e is TimeoutException);
    expect(await commands.book('ws', sessionId: 'yin', client: _camille), isA<ClientBookingLost>());
    expect(await commands.book('ws', sessionId: 'yin', client: _camille), isA<ClientBookingDone>());
    expect(port.ids.toSet(), hasLength(1));
    expect(roster.sessionOf('yin')!.places, hasLength(1));
  });

  test("the server's place: no price for whoever is not told, and never one without its currency", () {
    const base = {
      'starts_at': '2026-12-24T17:30:00Z',
      'check_in_opens_at': '2026-12-24T17:00:00Z',
      'check_in_open': false,
      'full': false,
      'waiting_list': true,
      'booked_state': null,
    };
    final bare = ClientPlace.fromJson('yin', base);
    expect((bare.price, bare.paysWith, bare.booked), (null, null, null));
    final paid = ClientPlace.fromJson('yin', const {
      ...base, 'price_minor': 1800, 'currency': 'EUR', 'vat_percent': 20, 'stays_open': true,
      'pays_with': {'name': 'Pass 10', 'sessions_left': 9},
    });
    expect((paid.price?.priceMinor, paid.price?.vatCharged, paid.paysWith?.left), (1800, true, 9));
    expect(() => ClientPlace.fromJson('yin', const {...base, 'price_minor': 1800}), throwsA(anything));
  });
}

/// Books, then loses the first answer.
class _LosesFirst implements ClientBookingPort {
  _LosesFirst(this._inner);

  final ClientBookingPort _inner;
  final List<String> ids = [];

  @override
  Future<ClientBookingOptions> options(String workspaceId) => _inner.options(workspaceId);

  @override
  Future<ClientPlace> place(String workspaceId, {required String sessionId, String? memberId}) =>
      _inner.place(workspaceId, sessionId: sessionId, memberId: memberId);

  @override
  Future<ClientBookingAnswer> book(String workspaceId,
      {required String requestId, required String sessionId, required ClientChoice client}) async {
    ids.add(requestId);
    final answer = await _inner.book(workspaceId, requestId: requestId, sessionId: sessionId, client: client);
    if (ids.length == 1) throw TimeoutException('lost');
    return answer;
  }
}
