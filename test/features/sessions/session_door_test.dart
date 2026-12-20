// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door check-in: the in-memory door keeps session_check_in_door_v1's rules (the Demo and the door screen's tests
// stand on it), and the commands keep one request id per badge until its answer is in, so a lost answer is resent
// without checking anybody in twice.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/application/session_door_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_door.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_door.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _now = DateTime.utc(2026, 12, 20, 10);

/// One class under way with Jade booked and Hugo checked in, and one in three hours with Louis booked.
InMemorySessionRoster _roster() {
  SessionRoster session(String id, DateTime start, List<RosterPlace> places) =>
      SessionRoster(
        sessionId: id,
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        state: RosterSessionState.scheduled,
        service: 'Yoga',
        practitioner: 'Ana',
        capacity: 8,
        places: places,
      );
  RosterPlace place(String who, RosterPlaceState state) => RosterPlace(
    bookingId: 'b-$who',
    memberId: 'm-$who',
    person: who,
    state: state,
  );
  return InMemorySessionRoster(
    sessions: [
      session('now', _now.subtract(const Duration(minutes: 10)), [
        place('jade', RosterPlaceState.booked),
        place('hugo', RosterPlaceState.attended),
      ]),
      session('later', _now.add(const Duration(hours: 3)), [
        place('louis', RosterPlaceState.booked),
      ]),
    ],
    mine: const {},
    now: () => _now,
  );
}

InMemorySessionDoor _door(InMemorySessionRoster roster) => InMemorySessionDoor(
  roster,
  memberOf: (token) =>
      const {'JADE': 'm-jade', 'LOUIS': 'm-louis', 'HUGO': 'm-hugo'}[token],
  opensBefore: const Duration(minutes: 30),
  closesAfter: const Duration(minutes: 30),
);

/// The door, failing its first [lost] calls as a dropped connection does after the server acted.
class _LosingDoor implements SessionDoorPort {
  _LosingDoor(this._inner, {required this.lost});

  final SessionDoorPort _inner;
  int lost;
  final List<String> requestIds = [];

  @override
  Future<DoorCheckIn> checkIn(
    String workspaceId, {
    required String requestId,
    required String badgeToken,
  }) async {
    requestIds.add(requestId);
    final done = await _inner.checkIn(
      workspaceId,
      requestId: requestId,
      badgeToken: badgeToken,
    );
    if (lost-- > 0) throw Exception('SocketException: connection reset');
    return done;
  }
}

void main() {
  test(
    'a badge checks its holder in to the class under way, from the door',
    () async {
      final roster = _roster();
      final done = await _door(roster)
          .checkIn('ws', requestId: 'r1', badgeToken: 'JADE');
      expect(done.memberId, 'm-jade');
      expect(done.answer.state, RosterPlaceState.attended);
      final place = roster.sessions
          .expand((s) => s.places)
          .firstWhere((p) => p.memberId == 'm-jade');
      expect(place.checkedInVia, 'door');
    },
  );

  test('the same request answers once more, marked replayed', () async {
    final door = _door(_roster());
    await door.checkIn('ws', requestId: 'r1', badgeToken: 'JADE');
    final again = await door.checkIn('ws', requestId: 'r1', badgeToken: 'JADE');
    expect(again.answer.replayed, isTrue);
  });

  test('an unknown or revoked badge, nothing open, and a withdrawn tablet are refused by name', () async {
    final roster = _roster();
    final door = _door(roster);
    Future<String> refusal(String token, String id) async {
      try {
        await door.checkIn('ws', requestId: id, badgeToken: token);
        return 'done';
      } on PostgrestException catch (e) {
        return '${e.code} ${e.details ?? ''}'.trim();
      }
    }

    expect(
      await refusal('NOBODY', 'r1'),
      '${DkCode.dko14} {"reason": "badge_unknown"}',
    );
    expect(
      await refusal('LOUIS', 'r2'),
      '${DkCode.dko14} {"reason": "no_booking"}',
    );
    door.enrolled = false;
    expect(await refusal('JADE', 'r3'), DkCode.dkn01);
    // nothing changed for anyone
    expect(
      roster.sessions
          .expand((s) => s.places)
          .where((p) => p.state == RosterPlaceState.attended)
          .map((p) => p.memberId),
      ['m-hugo'],
    );
  });

  test('a person already checked in is answered as they are', () async {
    final done = await _door(_roster())
        .checkIn('ws', requestId: 'r1', badgeToken: 'HUGO');
    expect(done.answer.state, RosterPlaceState.attended);
  });

  group('the commands', () {
    test(
      'a refusal is named once, and the next badge is a new request',
      () async {
        final losing = _LosingDoor(_door(_roster()), lost: 0);
        final commands = SessionDoorCommands(losing);
        final unknown = await commands.checkIn('ws', badgeToken: 'NOBODY');
        expect((unknown as DoorRefused).reason, DoorRefusal.badgeUnknown);
        final nothing = await commands.checkIn('ws', badgeToken: 'LOUIS');
        expect((nothing as DoorRefused).reason, DoorRefusal.nothingOpen);
        await commands.checkIn('ws', badgeToken: 'NOBODY');
        expect(losing.requestIds.toSet(), hasLength(3));
      },
    );

    test('a withdrawn tablet is told apart from an unknown badge', () async {
      final door = _door(_roster())..enrolled = false;
      final outcome = await SessionDoorCommands(door)
          .checkIn('ws', badgeToken: 'JADE');
      expect((outcome as DoorRefused).reason, DoorRefusal.tabletNotAllowed);
    });

    test('a lost answer keeps the request id: the badge again gets the first answer, nobody twice', () async {
      final losing = _LosingDoor(_door(_roster()), lost: 1);
      final commands = SessionDoorCommands(losing);
      expect(await commands.checkIn('ws', badgeToken: 'JADE'), isA<DoorLost>());
      final again = await commands.checkIn('ws', badgeToken: 'JADE');
      expect((again as DoorCheckedIn).checkIn.answer.replayed, isTrue);
      expect(losing.requestIds, hasLength(2));
      expect(losing.requestIds.toSet(), hasLength(1));
    });
  });

  test(
    'the answer of the server is read with the member the badge belongs to',
    () {
      final done = DoorCheckIn.fromJson(const {
        'booking_id': 'b-1',
        'state': 'attended',
        'checked_in_at': '2026-12-20T10:00:00Z',
        'member_id': 'm-1',
      });
      expect(done.memberId, 'm-1');
      expect(done.answer.state, RosterPlaceState.attended);
    },
  );
}
