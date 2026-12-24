// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5255 -- substitute requests in memory, for the Demo and the tests, as 1221 keeps them: only a session of the caller's
// practitioner, still scheduled and not yet started; a note of at most 2000 characters; one open request per session;
// the same request id answering the first outcome and refused for another request. Nobody decides in memory, and the
// session is never changed.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_roster.dart';
import '../domain/session_roster_refusal.dart';
import '../domain/session_substitute.dart';
import 'in_memory_session_roster.dart';

class InMemorySessionSubstitute implements SessionSubstitutePort {
  InMemorySessionSubstitute(this._roster);

  final InMemorySessionRoster _roster;
  final Map<String, ({String digest, SubstituteAnswer answer})> _answers = {};

  /// The open requests, one for each person and session: a second leader who cannot come is heard as well.
  final Set<({String sessionId, String? practitionerId})> _open = {};

  /// The sessions a substitute was asked for, with the note, in the order they were asked.
  final List<({String sessionId, String note})> asked = [];

  @override
  Future<SubstituteAnswer> ask(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String note,
  }) async {
    final session = _roster.ownSession(sessionId);
    if (session == null) throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire);
    final text = note.trim();
    if (text.length > substituteNoteMaxLength) throw _refused(DkCode.dko14, SessionRosterRefusal.note.wire);
    final digest = '$sessionId|$text';
    if (_answers[requestId] case final done?) {
      if (done.digest != digest) throw _refused(DkCode.dko10, '');
      return SubstituteAnswer(sessionId: sessionId, eventId: done.answer.eventId, replayed: true);
    }
    if (session.state != RosterSessionState.scheduled) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.notScheduled.wire);
    }
    if (!session.startsAt.isAfter(_roster.now())) throw _refused(DkCode.dko14, SessionRosterRefusal.started.wire);
    final asks = (sessionId: sessionId, practitionerId: _roster.practitionerId);
    if (_open.contains(asks)) throw _refused(DkCode.dko14, SessionRosterRefusal.asked.wire);
    final answer = SubstituteAnswer(sessionId: sessionId, eventId: 'substitute-$requestId');
    _open.add(asks);
    _answers[requestId] = (digest: digest, answer: answer);
    asked.add((sessionId: sessionId, note: text));
    return answer;
  }

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'refused', code: code, details: '{"reason": "$reason"}');
}
