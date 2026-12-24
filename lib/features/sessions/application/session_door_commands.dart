// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door check-in with recovery after a lost answer: one request id per badge, kept until the server answered. The
// same badge presented again after a dropped connection resends the same id, and the server replays its first answer,
// so nobody is checked in twice. An answer or a refusal ends the intent: the next presentation is a new one.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_door.dart';
import '../domain/session_roster_refusal.dart';

/// What became of one badge at the door; the door screen words each case.
sealed class DoorOutcome {
  const DoorOutcome();
}

/// The server checked the person in (or answered a check-in it had already made).
final class DoorCheckedIn extends DoorOutcome {
  const DoorCheckedIn(this.checkIn);

  final DoorCheckIn checkIn;
}

/// Why the door refused, read once from the server's code and detail so the screen words it without knowing the
/// wire: a tablet whose account was withdrawn reads differently from a person whose badge is unknown.
enum DoorRefusal {
  /// DKN01: this account is no longer an active wall tablet of the business, or the sessions are off.
  tabletNotAllowed,

  /// DKO14 badge_unknown: nobody holds this badge, or it was revoked (the server does not tell them apart).
  badgeUnknown,

  /// DKO14 no_booking: the person has no place in a session open for check-in now.
  nothingOpen,

  /// Any other refusal (the session closed meanwhile, staff marked the person absent): worded from the error itself.
  other,
}

/// The server refused: an unknown or revoked badge, nothing open now, or a tablet no longer allowed.
final class DoorRefused extends DoorOutcome {
  const DoorRefused(this.reason, this.error);

  final DoorRefusal reason;

  /// The server's refusal, for the words of an [DoorRefusal.other].
  final Object error;
}

/// The reason [error] names, from its code and, for DKO14, the detail's reason.
DoorRefusal _reasonOf(Object error) => switch (serverErrorCode(error)) {
  DkCode.dkn01 => DoorRefusal.tabletNotAllowed,
  DkCode.dko14 => switch (SessionRosterRefusal.ofDetails(
    serverErrorDetails(error),
  )) {
    SessionRosterRefusal.badgeUnknown => DoorRefusal.badgeUnknown,
    SessionRosterRefusal.noBooking => DoorRefusal.nothingOpen,
    _ => DoorRefusal.other,
  },
  _ => DoorRefusal.other,
};

/// The answer never came; presenting the same badge again is safe.
final class DoorLost extends DoorOutcome {
  const DoorLost(this.error);

  final Object error;
}

/// Sends badges read at the door, keeping a request id per badge while its answer is outstanding. One instance per
/// tablet: the door screen reads it from its provider.
class SessionDoorCommands {
  SessionDoorCommands(
    this._port, {
    this._newId = newRequestId,
    bool Function(Object)? isLost,
  }) : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionDoorPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each badge whose answer was lost. Keyed by the badge itself, held only in memory: the token
  /// dies with the tablet's process, as the place kiosk's does.
  final Map<String, String> _pending = {};

  /// Checks in the holder of [badgeToken]; never throws: every failure is an outcome.
  Future<DoorOutcome> checkIn(
    String workspaceId, {
    required String badgeToken,
  }) async {
    final again = _pending.containsKey(badgeToken);
    final id = _pending[badgeToken] ??= _newId();
    try {
      final done = await _port.checkIn(
        workspaceId,
        requestId: id,
        badgeToken: badgeToken,
      );
      _pending.remove(badgeToken);
      return DoorCheckedIn(done);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        // the id stays: the same badge again asks the server what it did the first time
        TraceLogger.instance.warn(
          'sessions',
          'a door check-in lost its answer',
          error: e,
          stackTrace: st,
        );
        return DoorLost(e);
      }
      TraceLogger.instance.warn(
        'sessions',
        'a door check-in was refused',
        error: e,
        stackTrace: st,
      );
      _pending.remove(badgeToken);
      return DoorRefused(_reasonOf(e), e);
    }
  }
}
