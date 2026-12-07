// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- what whoever manages the services does to the rooms and the practitioners of a business: add one,
// change it, retire it, bring it back. The server decides (1065); what it refused is told by one of two reasons, never by its
// sentence.
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../domain/session_resources.dart';

/// Why a change of a room or a practitioner was not made.
enum SessionResourceProblem {
  /// Another room in use already has the name.
  nameTaken,

  /// Anything else: no right, no connection, the sessions off, a rule of the server.
  failed,
}

class SessionResourceCommands {
  const SessionResourceCommands(this._repository, this._clock);

  final SessionResourceRepository _repository;
  final Clock _clock;

  /// A new room (no [id]) or the new name, kind, capacity and place (#4690) of [id].
  Future<SessionResourceProblem?> saveRoom(String workspaceId,
          {String? id, required String name, String kind = '', required int capacity, RoomPlace? place}) =>
      _do('save session room failed',
          () => _repository.saveRoom(workspaceId, id: id, name: name.trim(), kind: kind.trim(), capacity: capacity, place: place));

  /// Retires the room [id], or brings it back.
  Future<SessionResourceProblem?> setRoomRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire session room failed',
          () => _repository.setRoomRetired(workspaceId, id, retiredAt: retired ? _clock.now() : null));

  /// A new practitioner (no [id]) or what [draft] says of [id].
  Future<SessionResourceProblem?> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id}) =>
      _do('save session practitioner failed', () => _repository.savePractitioner(workspaceId, draft, id: id));

  /// Retires the practitioner [id], or brings them back.
  Future<SessionResourceProblem?> setPractitionerRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire session practitioner failed',
          () => _repository.setPractitionerRetired(workspaceId, id, retiredAt: retired ? _clock.now() : null));

  Future<SessionResourceProblem?> _do(String message, Future<Object?> Function() action) async {
    final problem = await guardSave(
      domain: 'sessions',
      message: message,
      action: () async {
        await action();
      },
      problem: (e) => serverErrorCode(e) == PgCode.uniqueViolation
          ? SessionResourceProblem.nameTaken.name
          : SessionResourceProblem.failed.name,
    );
    return problem == null ? null : SessionResourceProblem.values.byName(problem);
  }
}
