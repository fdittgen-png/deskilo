// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tiles of one member's management sheet on the members page (moved out of members_screen.dart by #5271,
// unchanged).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../directory/presentation/member_employment_tile.dart';
import '../../../money/presentation/widgets/consumption_sheet.dart';
import '../../../money/presentation/widgets/negotiation_card.dart';
import '../../domain/member.dart';
import '../../domain/member_sheet_actions.dart';
import '../../domain/overage_policy.dart';
import '../member_admin_actions.dart';
import 'member_roles_card.dart';
import 'open_conversation.dart';

/// One sheet action, as it is drawn: its key, icon, label and handler.
typedef _SheetTile = (String key, IconData icon, String label,
    VoidCallback onTap);

/// The tiles of one member's sheet (what is offered is decided by
/// [memberSheetActions]); every handler runs on the SCREEN's [context].
class MemberSheetTiles {
  const MemberSheetTiles(
    this.context,
    this.ref,
    this.member,
    this.name, {
    required this.isOwner,
    required this.negotiationVisible,
    this.employeesOn = false,
  });

  final BuildContext context;
  final WidgetRef ref;
  final Member member;
  final String name;
  final bool isOwner;
  final bool negotiationVisible;

  /// The employment has a section in the member's record, and the tile here leads to it.
  final bool employeesOn;

  /// The tile of [action].
  Widget of(MemberSheetAction action) {
    final l10n = context.l10n;
    return switch (action) {
      MemberSheetAction.employment when employeesOn => _sheetAction((
        'members-action-employment',
        Icons.work_outline,
        l10n.employmentTitle,
        () => openRecord(context, Routes.members, member.id),
      )),
      MemberSheetAction.employment =>
        MemberEmploymentTile(member: member.id, editable: isOwner),
      MemberSheetAction.negotiation => Row(
        children: [
          Expanded(
            child: MemberNegotiationTile(
              memberId: member.id,
              memberName: name,
              isOwner: isOwner,
            ),
          ),
          if (negotiationVisible)
            HelpDot(
              l10n.helpHintMembersTipNegotiationTopic,
              anchor: HelpAnchor.membersNegotiation,
            ),
        ],
      ),
      _ => _sheetAction((_membership(action) ?? _access(action))!),
    };
  }

  /// The membership, money and allowance rows.
  _SheetTile? _membership(MemberSheetAction action) {
    final l10n = context.l10n;
    return switch (action) {
      // #494 — the standing financial agreement, sent by owner/admin.
      MemberSheetAction.sendAgreement => (
        'members-action-send-agreement',
        Icons.handshake_outlined,
        l10n.memberSendAgreement,
        () => sendMemberAgreement(context, ref, member, name),
      ),
      // Messaging (#456, refactor): the member's CONVERSATION — read the
      // whole exchange and send from the same thread every other surface
      // opens.
      MemberSheetAction.messages => (
        'members-action-messages-action',
        Icons.chat_outlined,
        l10n.messagesTitle,
        () => openDirectConversation(context, ref, memberId: member.id),
      ),
      // New-member validation (0052): a pending membership offers the
      // decision first — approve activates, reject exits. The quorum path
      // on the events feed stays available in parallel.
      MemberSheetAction.approveJoin => (
        'members-action-approve',
        Icons.how_to_reg_outlined,
        l10n.memberApprove,
        () => decideMemberJoin(context, ref, member, approve: true),
      ),
      MemberSheetAction.rejectJoin => (
        'members-action-reject-join',
        Icons.person_off_outlined,
        l10n.memberRejectJoin,
        () => decideMemberJoin(context, ref, member, approve: false),
      ),
      MemberSheetAction.addConsumption => (
        'members-action-consumption-add-for-member',
        Icons.room_service_outlined,
        l10n.consumptionAddForMember(name),
        () => showConsumptionSheet(
          context,
          ref,
          subjectMemberId: member.id,
          subjectName: name,
        ),
      ),
      MemberSheetAction.subscription => (
        'members-action-subscription-label',
        Icons.percent,
        l10n.memberSubscriptionLabel,
        () => pickMemberSubscription(context, ref, member),
      ),
      MemberSheetAction.overagePolicy => (
        'members-action-overage-policy-label',
        member.overagePolicy == OveragePolicy.blocked
            ? Icons.speed_outlined
            : Icons.speed,
        l10n.memberOveragePolicyLabel,
        () => pickMemberOveragePolicy(context, ref, member),
      ),
      MemberSheetAction.reservationLimit => (
        'members-action-reservation-limit-label',
        Icons.stacked_bar_chart_outlined,
        l10n.memberReservationLimitLabel,
        () => pickMemberReservationLimit(context, ref, member),
      ),
      MemberSheetAction.simultaneousLimit => (
        'members-action-simultaneous-limit-label',
        Icons.splitscreen_outlined,
        l10n.memberSimultaneousLimitLabel,
        () => pickMemberSimultaneousLimit(context, ref, member),
      ),
      // Whole-level reservations (0050): grant/revoke.
      MemberSheetAction.levelPermission => (
        'members-action-level-permission-allowed',
        member.canReserveLevel ? Icons.layers : Icons.layers_outlined,
        member.canReserveLevel
            ? l10n.levelPermissionAllowed
            : l10n.levelPermissionDenied,
        () => toggleMemberLevelPermission(context, ref, member),
      ),
      _ => null,
    };
  }

  /// The badge, role, co-ownership, kiosk and status rows.
  _SheetTile? _access(MemberSheetAction action) {
    final l10n = context.l10n;
    return switch (action) {
      MemberSheetAction.badges => (
        'members-action-badges-tooltip',
        Icons.qr_code_2_outlined,
        l10n.memberBadgesTooltip,
        () => showMemberBadgesDialog(context, ref, member, name),
      ),
      // #2085 — with roleAssignment, "Add a role" offers the Administrator
      // role and the space's own, each with its rule.
      MemberSheetAction.addRole => (
        'members-action-roles-add',
        Icons.badge_outlined,
        l10n.memberRolesAdd,
        () => showRoleAssignSheet(context, ref, member, name),
      ),
      MemberSheetAction.makeAdminOrMember => (
        'members-action-make-member',
        member.isAdmin
            ? Icons.remove_moderator_outlined
            : Icons.add_moderator_outlined,
        member.isAdmin ? l10n.memberMakeMember : l10n.memberMakeAdmin,
        () => requestMemberRoleChange(context, ref, member),
      ),
      // Co-ownership (0058): owner-level callers appoint active/passive
      // co-owners; a co-owner can be promoted to FULL owner on the spot.
      MemberSheetAction.coOwnerAppoint => (
        'members-action-co-owner-action',
        switch (member.coOwner) {
          CoOwnerStatus.active => Icons.workspace_premium,
          CoOwnerStatus.passive => Icons.workspace_premium_outlined,
          CoOwnerStatus.none => Icons.badge_outlined,
        },
        l10n.coOwnerAction,
        () => pickMemberCoOwner(context, ref, member),
      ),
      MemberSheetAction.coOwnerActivate => (
        'members-action-co-owner-activate',
        Icons.military_tech_outlined,
        l10n.coOwnerActivate,
        () => activateMemberCoOwner(context, ref, member),
      ),
      MemberSheetAction.kioskToggle => (
        'members-action-unmake-kiosk',
        member.isKiosk ? Icons.tablet_mac : Icons.tablet_mac_outlined,
        member.isKiosk ? l10n.memberUnmakeKiosk : l10n.memberMakeKiosk,
        () => toggleMemberKiosk(context, ref, member),
      ),
      // Kiosk self-revert (0056): the kiosk account manages its OWN row
      // here too, not only in Settings.
      MemberSheetAction.kioskSelfRevert => (
        'members-action-unmake-kiosk-2',
        Icons.tablet_mac,
        l10n.memberUnmakeKiosk,
        () => revertMyKiosk(context, ref, member),
      ),
      // Pause/reactivate was a hidden long-press before — now a visible,
      // named action.
      MemberSheetAction.pauseOrReactivate => (
        'members-action-reactivate',
        member.status == MemberStatus.paused
            ? Icons.play_circle_outline
            : Icons.pause_circle_outline,
        member.status == MemberStatus.paused
            ? l10n.memberReactivate
            : l10n.memberPause,
        () => toggleMemberPaused(context, ref, member),
      ),
      _ => null,
    };
  }

  /// One labeled sheet action: closes the sheet, then runs its handler
  /// with the SCREEN's context (the sheet's dies with the pop).
  Widget _sheetAction(_SheetTile tile) {
    final (key, icon, label, onTap) = tile;
    // Builder: the tile's own context lives under the sheet route, so the
    // pop closes the SHEET — the action then runs on the screen's context.
    return Builder(
      builder: (tileContext) => ListTile(
        key: ValueKey(key),
        leading: Icon(icon),
        title: Text(label),
        onTap: () {
          Navigator.of(tileContext).pop();
          onTap();
        },
      ),
    );
  }
}
