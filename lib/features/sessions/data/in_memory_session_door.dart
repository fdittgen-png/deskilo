// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door check-in in memory, for the Demo and the tests: the same rules as session_check_in_door_v1 over the
// in-memory rosters. A badge resolves to a member or to nobody; a tablet whose account was withdrawn is refused as the
// server refuses it; the person's place nearest its start among the sessions open now is checked in, a place already
// attended last; the same request answers the same.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_door.dart';
import '../domain/session_roster.dart';
import '../domain/session_roster_refusal.dart';
import 'in_memory_session_roster.dart';

/// The door check-in over [InMemorySessionRoster]: the Demo's wall tablet, and the door screen's tests.
class InMemorySessionDoor implements SessionDoorPort {
  /// [memberOf] resolves a badge to its member (null: nobody holds it, or it was revoked); [opensBefore] and
  /// [closesAfter] are the business's check-in window around a session, as its settings give them.
  InMemorySessionDoor(
    this._roster, {
    required this._memberOf,
    required this.opensBefore,
    required this.closesAfter,
  });

  final InMemorySessionRoster _roster;
  final String? Function(String badgeToken) _memberOf;
  final Duration opensBefore;
  final Duration closesAfter;
  final Map<String, DoorCheckIn> _answers = {};

  /// Whether this tablet's account is still an active wall tablet; a test or the Demo withdraws it.
  bool enrolled = true;

  @override
  Future<DoorCheckIn> checkIn(
    String workspaceId, {
    required String requestId,
    required String badgeToken,
  }) async {
    if (!enrolled) throw _refused(DkCode.dkn01, null);
    if (_answers[requestId] case final a?) {
      return DoorCheckIn(answer: _replayed(a.answer), memberId: a.memberId);
    }
    final memberId = _memberOf(badgeToken);
    if (memberId == null) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.badgeUnknown.wire);
    }
    final place =
        _placeOpenNow(memberId) ??
        (throw _refused(DkCode.dko14, SessionRosterRefusal.noBooking.wire));
    // the roster's own check-in keeps its rules (closed, marked absent) and its answer, marked as from the door
    final answer = await _roster.checkIn(
      workspaceId,
      requestId: '$requestId:door',
      bookingId: place.bookingId,
      via: 'door',
    );
    return _answers[requestId] = DoorCheckIn(
      answer: answer,
      memberId: memberId,
    );
  }

  /// The member's place among the sessions open for check-in now: not yet attended first, then nearest its start —
  /// the server's order, so a person booked twice in a row is checked in where they are expected next.
  RosterPlace? _placeOpenNow(String memberId) {
    final now = _roster.now();
    final open =
        [
          for (final s in _roster.sessions)
            if (s.state == RosterSessionState.scheduled &&
                !now.isBefore(s.startsAt.subtract(opensBefore)) &&
                !now.isAfter(s.endsAt.add(closesAfter)))
              for (final p in s.places)
                if (p.memberId == memberId &&
                    p.state != RosterPlaceState.unknown)
                  (session: s, place: p),
        ]..sort((a, b) {
          final attended = (a.place.state == RosterPlaceState.attended ? 1 : 0)
              .compareTo(b.place.state == RosterPlaceState.attended ? 1 : 0);
          if (attended != 0) return attended;
          return a.session.startsAt
              .difference(now)
              .abs()
              .compareTo(b.session.startsAt.difference(now).abs());
        });
    return open.firstOrNull?.place;
  }

  static RosterAnswer _replayed(RosterAnswer a) => RosterAnswer(
    bookingId: a.bookingId,
    state: a.state,
    checkedInAt: a.checkedInAt,
    replayed: true,
  );

  static PostgrestException _refused(String code, String? reason) =>
      PostgrestException(
        message: 'refused',
        code: code,
        details: reason == null ? null : '{"reason": "$reason"}',
      );
}
