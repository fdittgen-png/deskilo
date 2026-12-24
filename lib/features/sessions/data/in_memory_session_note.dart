// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- the session notes in memory, for the Demo and the tests, as 1230 keeps them: whoever books for any
// practitioner reads and writes every session's note; a holder of viewRoster only those of the sessions they teach (an
// organiser of a session does not); nobody else any. At most 500 characters, trimmed; an empty note removes it; who wrote it last and
// when are kept.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../domain/session_note.dart';
import '../domain/session_roster.dart';
import '../domain/session_roster_refusal.dart';
import 'in_memory_session_roster.dart';

class InMemorySessionNotes implements SessionNotePort {
  /// The notes of [_roster]'s sessions, read and written by someone holding [_rights], named [_writer];
  /// [notes] the ones already written.
  InMemorySessionNotes(
    this._roster, {
    required this._rights,
    this._writer = '',
    Map<String, SessionNote> notes = const {},
  }) {
    _notes.addAll(notes);
  }

  final InMemorySessionRoster _roster;
  final Set<WorkspacePermission> _rights;
  final String _writer;
  final Map<String, SessionNote> _notes = {};

  @override
  Future<SessionNote> read(
    String workspaceId, {
    required String sessionId,
  }) async {
    _guard(sessionId);
    return _notes[sessionId] ?? SessionNote(sessionId: sessionId);
  }

  @override
  Future<SessionNote> write(
    String workspaceId, {
    required String sessionId,
    required String text,
  }) async {
    _guard(sessionId);
    final note = text.trim();
    if (note.length > sessionNoteMaxLength) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.note.wire);
    }
    if (note.isEmpty) {
      _notes.remove(sessionId);
      return SessionNote(sessionId: sessionId);
    }
    return _notes[sessionId] = SessionNote(
      sessionId: sessionId,
      text: note,
      writtenBy: _writer,
      writtenAt: _roster.now(),
    );
  }

  /// The roster's rights on [sessionId], as `session_note_session` checks them.
  void _guard(String sessionId) {
    final any =
        _rights.contains(WorkspacePermission.manageReservations) ||
        _rights.contains(WorkspacePermission.manageServices);
    if (!any && !_rights.contains(WorkspacePermission.viewRoster)) {
      throw _refused(DkCode.dkn01, '');
    }
    final session = _roster.sessionOf(sessionId);
    if (session == null ||
        (session.state != RosterSessionState.scheduled &&
            session.state != RosterSessionState.completed)) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire);
    }
    if (!any && !_roster.teaches(sessionId)) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.notAssigned.wire);
    }
  }

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(
        message: 'refused',
        code: code,
        details: '{"reason": "$reason"}',
      );
}
