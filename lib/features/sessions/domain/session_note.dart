// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- a short logistical note per session, written and read from the roster (1230): "room changed", "bring mats".
// Whoever may see the session's roster as its practitioner, or books for any practitioner, reads and writes it. It is
// never about a client's health or case: those belong to the client records.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The longest note a session keeps (`session_notes_body_length`, `session_note_write_v1`).
const int sessionNoteMaxLength = 500;

/// The note of one session: its [text] (null when there is none), who wrote it last and when.
@immutable
class SessionNote {
  const SessionNote({
    required this.sessionId,
    this.text,
    this.writtenBy,
    this.writtenAt,
  });

  factory SessionNote.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_note_v1');
    return SessionNote(
      sessionId: r.string('session_id'),
      text: r.stringOrNull('note'),
      writtenBy: r.stringOrNull('written_by'),
      writtenAt: r.dateTimeOrNull('written_at'),
    );
  }

  final String sessionId;
  final String? text;

  /// The name of who wrote it last; empty when they have none.
  final String? writtenBy;
  final DateTime? writtenAt;

  /// Whether the session has a note.
  bool get isWritten => text?.isNotEmpty ?? false;
}

/// Where session notes are read and written: the server, or the Demo.
abstract interface class SessionNotePort {
  /// The note of [sessionId].
  Future<SessionNote> read(String workspaceId, {required String sessionId});

  /// Writes the whole note of [sessionId] ([text] trimmed; empty removes it) and answers it as [read] does. Sent
  /// twice, the same note.
  Future<SessionNote> write(
    String workspaceId, {
    required String sessionId,
    required String text,
  });
}
