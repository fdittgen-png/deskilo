// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- what whoever manages the services does to the rooms and the practitioners of a business: add one,
// change it, retire it, bring it back. The server decides (1065); what it refused is told by one of two reasons, never by its
// sentence.
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../domain/session_resources.dart';
import 'session_refused.dart';

/// Why a change of a room or a practitioner was not made.
enum SessionResourceProblem {
  /// Another room, or practitioner, in use already has the name.
  nameTaken,

  /// #4800 -- the member is already a practitioner: one practitioner per member (session_practitioners_one_member).
  memberTaken,

  /// The member chosen as a practitioner's account is not an active member of the business.
  accountUnknown,

  /// #4801 -- another manager changed it since it was read: nothing was saved, it is read again.
  changed,

  /// Anything else: no right, no connection, the sessions off, a rule of the server.
  failed,
}

class SessionResourceCommands {
  const SessionResourceCommands(this._repository, this._clock);

  final SessionResourceRepository _repository;
  final Clock _clock;

  /// A new room (no [id]) or the new name, kind, capacity and place (#4690) of [id].
  Future<SessionRefused<SessionResourceProblem>?> saveRoom(String workspaceId, RoomDraft room,
          {String? id, int? expectedRevision}) =>
      _do('save session room failed',
          () => _repository.saveRoom(
              workspaceId,
              (name: room.name.trim(), kind: room.kind.trim(), capacity: room.capacity, place: room.place),
              id: id,
              expectedRevision: expectedRevision));

  /// Retires the room [id], or brings it back.
  Future<SessionRefused<SessionResourceProblem>?> setRoomRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire session room failed',
          () => _repository.setRoomRetired(workspaceId, id, retiredAt: retired ? _clock.now() : null));

  /// A new practitioner (no [id]) or what [draft] says of [id].
  Future<SessionRefused<SessionResourceProblem>?> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id, int? expectedRevision}) =>
      _do('save session practitioner failed', () => _repository.savePractitioner(workspaceId, draft, id: id, expectedRevision: expectedRevision));

  /// Retires the practitioner [id], or brings them back.
  Future<SessionRefused<SessionResourceProblem>?> setPractitionerRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire session practitioner failed',
          () => _repository.setPractitionerRetired(workspaceId, id, retiredAt: retired ? _clock.now() : null));

  /// The practitioner [id], who is the person asking, agrees that clients read their name.
  Future<SessionRefused<SessionResourceProblem>?> agreeToBeNamed(String workspaceId, String id) =>
      _do('agree to be named failed', () => _repository.agreeToBeNamed(workspaceId, id));

  /// Links the practitioner just saved as [name], found [among] those read since, to the member [memberId]; whether it went
  /// through. The save answers no id,
  /// but no two practitioners in use have one name, and a second try finds the same one.
  Future<bool> linkNewPractitioner(
    String workspaceId, {
    required Future<List<SessionPractitioner>> among,
    required String name,
    required String memberId,
  }) async {
    SessionPractitioner? made;
    final unread = await _do('read a new practitioner failed', () async {
      return made = (await among).where((p) => !p.retired && p.displayName == name).firstOrNull;
    });
    final found = made;
    if (unread != null || found == null) return false;
    if (found.memberId == memberId) return true;
    final link = await setPractitionerAccount(workspaceId, found.id, memberId: memberId, expectedRevision: found.revision);
    return link.refused == null;
  }

  /// Links the practitioner [id] to the member [memberId], or takes the link back when it is null; answers the account they
  /// have now with their new revision, or what was refused.
  Future<({PractitionerAccount? saved, SessionRefused<SessionResourceProblem>? refused})> setPractitionerAccount(
      String workspaceId, String id, {required String? memberId, required int expectedRevision}) async {
    PractitionerAccount? saved;
    final refused = await _do('set the account of a practitioner failed', () async => saved = await _repository
        .setPractitionerAccount(workspaceId, id, memberId: memberId, expectedRevision: expectedRevision));
    return (saved: refused == null ? saved : null, refused: refused);
  }

  Future<SessionRefused<SessionResourceProblem>?> _do(String message, Future<Object?> Function() action) async {
    Object? refused;
    final problem = await guardSave(
      domain: 'sessions',
      message: message,
      action: () async {
        await action();
      },
      problem: (e) => switch (refused = e) {
        // the index a unique violation names tells which: one practitioner per member, else the name
        _ when serverErrorCode(e) == PgCode.uniqueViolation && _names(e, _oneMemberIndex) =>
          SessionResourceProblem.memberTaken.name,
        _ when serverErrorCode(e) == PgCode.uniqueViolation => SessionResourceProblem.nameTaken.name,
        _ when _accountProblems[serverErrorDetails(e)] != null => _accountProblems[serverErrorDetails(e)]!.name,
        _ when serverErrorCode(e) == DkCode.dko05 => SessionResourceProblem.changed.name,
        _ => SessionResourceProblem.failed.name,
      },
    );
    return problem == null ? null : SessionRefused(SessionResourceProblem.values.byName(problem), refused);
  }
}

/// What the server's detail says of an account that cannot be linked (1366).
const _accountProblems = {
  'account_taken': SessionResourceProblem.memberTaken,
  'account_unknown': SessionResourceProblem.accountUnknown,
};

/// The unique index of one practitioner per member (1065).
const _oneMemberIndex = 'session_practitioners_one_member';

/// Whether [e]'s message or details name [index].
bool _names(Object e, String index) =>
    (serverErrorMessage(e) ?? '').contains(index) || (serverErrorDetails(e) ?? '').contains(index);
