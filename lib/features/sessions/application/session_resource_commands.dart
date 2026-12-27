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

/// How the link of a new practitioner to their member ended.
enum NewPractitionerLink {
  /// The two are linked.
  linked,

  /// The practitioner belongs to another member meanwhile, and stays theirs.
  ofAnother,

  /// It did not go through; it can be tried again.
  open,
}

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

  /// A new practitioner (no [id]) or what [draft] says of [id]; answers the id of the one saved, or what was refused.
  Future<({String? id, SessionRefused<SessionResourceProblem>? refused})> savePractitioner(
    String workspaceId,
    PractitionerDraft draft, {
    String? id,
    int? expectedRevision,
  }) async {
    String? saved;
    final refused = await _do('save session practitioner failed',
        () async => saved = await _repository.savePractitioner(workspaceId, draft, id: id, expectedRevision: expectedRevision));
    return (id: saved, refused: refused);
  }

  /// Retires the practitioner [id], or brings them back.
  Future<SessionRefused<SessionResourceProblem>?> setPractitionerRetired(String workspaceId, String id, {required bool retired}) =>
      _do('retire session practitioner failed',
          () => _repository.setPractitionerRetired(workspaceId, id, retiredAt: retired ? _clock.now() : null));

  /// The practitioner [id], who is the person asking, agrees that clients read their name.
  Future<SessionRefused<SessionResourceProblem>?> agreeToBeNamed(String workspaceId, String id) =>
      _do('agree to be named failed', () => _repository.agreeToBeNamed(workspaceId, id));

  /// Links the new practitioner [id], the id their save answered, to the member [memberId], as [among] reads them now. A
  /// practitioner another member has meanwhile stays theirs. It can be sent again: a link that is there already is done.
  Future<NewPractitionerLink> linkNewPractitioner(
    String workspaceId,
    String id, {
    required Future<List<SessionPractitioner>> among,
    required String memberId,
  }) async {
    SessionPractitioner? made;
    final unread = await _do('read a new practitioner failed', () async => made = (await among).where((p) => p.id == id).firstOrNull);
    final found = made;
    if (unread != null || found == null) return NewPractitionerLink.open;
    if (found.memberId case final holder?) {
      return holder == memberId ? NewPractitionerLink.linked : NewPractitionerLink.ofAnother;
    }
    // over the revision just read only: whoever links the practitioner in between is not written over
    final link = await setPractitionerAccount(workspaceId, id, memberId: memberId, expectedRevision: found.revision);
    return link.refused == null ? NewPractitionerLink.linked : NewPractitionerLink.open;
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
