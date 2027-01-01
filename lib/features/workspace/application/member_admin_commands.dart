// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825, #4746 — what an admin asks of ONE member, said as the change they
// mean: pause or resume, kiosk on or off, the whole-level grant flipped, admin
// asked for or taken away, the home site set (the default site stored as none).
// The member admin actions call these; none reaches the repository itself.
import '../../../core/backend/open_requests.dart';
import '../../../core/failure/app_failure.dart' show CommandOutcome, CommandRefused;
import '../../../core/ids/request_id.dart';
import '../domain/badge_repository.dart';
import '../domain/member.dart';
import '../domain/overage_policy.dart';
import '../domain/workspace_repository.dart';

/// The request that ends one membership, across the tries of whoever asks. After a lost answer the same request goes again,
/// for the first one may have reached the server; only a refusal, which is an answer, is followed by a new one.
class EndMembershipAttempt {
  /// The id the next try carries.
  String get requestId => _requestId;
  String _requestId = newRequestId();

  /// Takes a new request where [outcome] says that the last one was refused.
  void settled(CommandOutcome<void> outcome) {
    if (outcome is CommandRefused) _requestId = newRequestId();
  }
}

class MemberAdminCommands {
  const MemberAdminCommands(this._members, this._requests);

  final WorkspaceRepository _members;
  final OpenRequests _requests;

  Future<void> setOveragePolicy(Member member, OveragePolicy policy) =>
      _members.updateMemberOveragePolicy(member.id, policy);

  /// A paused member resumes; any other is paused.
  Future<void> togglePaused(Member member) => _members.updateMemberStatus(
    member.id,
    member.status == MemberStatus.paused
        ? MemberStatus.active
        : MemberStatus.paused,
  );

  /// Ends the membership of [memberId]; a validator may have to decide it first. [attempt] holds the request across the tries.
  Future<void> endMembership(String memberId, EndMembershipAttempt attempt) =>
      _members.updateMemberStatus(memberId, MemberStatus.exited, requestId: attempt.requestId);

  Future<void> toggleKiosk(Member member) =>
      _members.setMemberKiosk(member.id, isKiosk: !member.isKiosk);

  /// The kiosk account reverting itself (0056).
  Future<void> revertMyKiosk(Member member) =>
      _members.unsetMyKiosk(member.workspaceId);

  Future<void> toggleLevelPermission(Member member) => _members
      .setMemberLevelPermission(member.id, allowed: !member.canReserveLevel);

  Future<void> setCoOwner(Member member, CoOwnerStatus status) =>
      _members.setCoOwner(member.id, status);

  Future<void> activateCoOwner(Member member) =>
      _members.activateCoOwner(member.id);

  /// An admin is asked to step down, anyone else to become one (0035); once,
  /// also when it is asked again because the answer did not come.
  Future<void> requestAdminToggle(String workspaceId, Member member) => _requests.send(
    ('role change', workspaceId, member.id, !member.isAdmin),
    (requestId) => _members.requestRoleChange(
      workspaceId,
      memberId: member.id,
      makeAdmin: !member.isAdmin,
      requestId: requestId,
    ),
  );

  Future<void> setReservationLimit(Member member, int? limit) =>
      _members.setMemberReservationLimit(member.id, limit);

  Future<void> setSimultaneousLimit(Member member, int? limit) =>
      _members.setMemberSimultaneousLimit(member.id, limit);

  /// Admits or turns away a pending member, on the account that decided.
  Future<void> decideJoin(
    Member member, {
    required bool approve,
    required String comment,
    required String account,
  }) => _members.decideMemberJoin(
    member.id,
    approve: approve,
    comment: comment,
    expectedAccount: account,
  );

  /// [siteId] empty is the workspace's default site, stored as none.
  Future<void> setHomeSite(Member member, String siteId) =>
      _members.setMemberHomeSite(member.id, siteId.isEmpty ? null : siteId);

  /// The badge operations of one member's badge manager (0043, 0046, 0055).
  BadgeRepository get badges => _members;
}
