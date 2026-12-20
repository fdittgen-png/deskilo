// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door check-in of sessions: an enrolled wall tablet reads a person's badge and the server checks them in to
// their place in the session open for check-in now (session_check_in_door_v1). The server decides everything: who
// the badge belongs to, which session is open, the window; the app only sends the badge and words the answer.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'session_roster.dart';

/// What the door answered: the place checked in and whose it is, so the tablet can greet the person by name.
@immutable
class DoorCheckIn {
  const DoorCheckIn({required this.answer, required this.memberId});

  /// Reads the server's answer: the roster answer's fields and the member the badge belongs to.
  factory DoorCheckIn.fromJson(Object? json) => DoorCheckIn(
    answer: RosterAnswer.fromJson(json),
    memberId: JsonReader.of(
      json,
      context: 'session_check_in_door_v1',
    ).string('member_id'),
  );

  /// The place's new state, as a roster check-in answers it (replayed when the same request was answered before).
  final RosterAnswer answer;

  /// The member whose badge was read.
  final String memberId;
}

/// Where the tablet at the door checks a person in: the server, or the Demo in memory.
abstract interface class SessionDoorPort {
  /// Checks in the holder of [badgeToken] to their place in the session open for check-in now. Refused with DKO14
  /// `badge_unknown` for a badge nobody holds (or one revoked), `no_booking` when nothing is open for them, and DKN01
  /// when this account is not an active wall tablet of the business or the sessions are off.
  Future<DoorCheckIn> checkIn(
    String workspaceId, {
    required String requestId,
    required String badgeToken,
  });
}
