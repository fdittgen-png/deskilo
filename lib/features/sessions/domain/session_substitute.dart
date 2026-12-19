// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5255 -- a practitioner asks for a substitute for a session of their own, still to come (1221): a request those who
// plan sessions read and decide. The session keeps its practitioner until a planner changes it; nothing here changes it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The longest note the server takes with a request (`session_substitute_request_v1`).
const int substituteNoteMaxLength = 2000;

/// The answer of a substitute request: the pending request's [eventId]; [replayed] when the same request was answered
/// before.
@immutable
class SubstituteAnswer {
  const SubstituteAnswer({required this.sessionId, required this.eventId, this.replayed = false});

  factory SubstituteAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_substitute_request_v1');
    return SubstituteAnswer(
      sessionId: r.string('session_id'),
      eventId: r.string('event_id'),
      replayed: r.boolOr('replayed', fallback: false),
    );
  }

  final String sessionId;
  final String eventId;
  final bool replayed;
}

/// Where a substitute is asked for: the server, or the Demo.
abstract interface class SessionSubstitutePort {
  /// Asks those who plan sessions for a substitute for [sessionId], the caller's own; [note] says what they should
  /// know (may be empty). The same [requestId] answers the first outcome.
  Future<SubstituteAnswer> ask(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String note,
  });
}
