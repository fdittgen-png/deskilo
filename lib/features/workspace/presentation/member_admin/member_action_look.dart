// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How each action on a member is drawn and what it starts, once for the sheet of the members' list and for the member's
// page: its icon, its words and its command.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/presentation/widgets/consumption_sheet.dart';
import '../../domain/member.dart';
import '../../domain/member_actions.dart';
import '../../domain/overage_policy.dart';
import '../member_admin_actions.dart';
import '../widgets/member_roles_card.dart';
import '../widgets/open_conversation.dart';

/// The icon and the words of an action, and what a tap on it runs.
typedef MemberActionLook = ({IconData icon, String label, VoidCallback run});

/// The look of [action] for [member], shown as [name]; it runs on [context], which outlives a sheet that closes first.
/// Null for the negotiation, which is drawn by its own tile on both surfaces.
MemberActionLook? memberActionLook(
  BuildContext context,
  WidgetRef ref,
  MemberAction action, {
  required Member member,
  required String name,
}) {
  final words = context.l10n;
  return _membershipLook(context, ref, words, action, member, name) ??
      _standingLook(context, ref, words, action, member, name);
}

/// The looks of what a member is told, pays and may reserve; null for every other action.
MemberActionLook? _membershipLook(
  BuildContext context,
  WidgetRef ref,
  AppLocalizations l10n,
  MemberAction action,
  Member member,
  String name,
) => switch (action) {
  MemberAction.agreement => (
    icon: Icons.handshake_outlined,
    label: l10n.memberSendAgreement,
    run: () => sendMemberAgreement(context, ref, member, name),
  ),
  MemberAction.message => (
    icon: Icons.chat_bubble_outline,
    label: l10n.messagesTitle,
    run: () => openDirectConversation(context, ref, memberId: member.id),
  ),
  MemberAction.service => (
    icon: Icons.room_service_outlined,
    label: l10n.memberPageAddService,
    run: () => showConsumptionSheet(context, ref, subjectMemberId: member.id, subjectName: name),
  ),
  MemberAction.subscription => (
    icon: Icons.percent,
    label: l10n.memberSubscriptionLabel,
    run: () => pickMemberSubscription(context, ref, member),
  ),
  MemberAction.overage => (
    icon: member.overagePolicy == OveragePolicy.blocked ? Icons.speed_outlined : Icons.speed,
    label: l10n.memberOveragePolicyLabel,
    run: () => pickMemberOveragePolicy(context, ref, member),
  ),
  MemberAction.reservationLimit => (
    icon: Icons.stacked_bar_chart_outlined,
    label: l10n.memberReservationLimitLabel,
    run: () => pickMemberReservationLimit(context, ref, member),
  ),
  MemberAction.simultaneousLimit => (
    icon: Icons.splitscreen_outlined,
    label: l10n.memberSimultaneousLimitLabel,
    run: () => pickMemberSimultaneousLimit(context, ref, member),
  ),
  MemberAction.levelPermission => (
    icon: member.canReserveLevel ? Icons.layers : Icons.layers_outlined,
    label: member.canReserveLevel ? l10n.levelPermissionAllowed : l10n.levelPermissionDenied,
    run: () => toggleMemberLevelPermission(context, ref, member),
  ),
  _ => null,
};

/// The looks of who a member is here: let in, badges, roles, co-owner, terminal, paused; null for every other action.
MemberActionLook? _standingLook(
  BuildContext context,
  WidgetRef ref,
  AppLocalizations l10n,
  MemberAction action,
  Member member,
  String name,
) => switch (action) {
  MemberAction.approveJoin => (
    icon: Icons.how_to_reg_outlined,
    label: l10n.memberApprove,
    run: () => decideMemberJoin(context, ref, member, approve: true),
  ),
  MemberAction.rejectJoin => (
    icon: Icons.person_off_outlined,
    label: l10n.memberRejectJoin,
    run: () => decideMemberJoin(context, ref, member, approve: false),
  ),
  MemberAction.badges => (
    icon: Icons.qr_code_2_outlined,
    label: l10n.memberBadgesTooltip,
    run: () => showMemberBadgesDialog(context, ref, member, name),
  ),
  MemberAction.addRole => (
    icon: Icons.badge_outlined,
    label: l10n.memberRolesAdd,
    run: () => showRoleAssignSheet(context, ref, member, name),
  ),
  MemberAction.makeAdminOrMember => (
    icon: member.isAdmin ? Icons.remove_moderator_outlined : Icons.add_moderator_outlined,
    label: member.isAdmin ? l10n.memberMakeMember : l10n.memberMakeAdmin,
    run: () => requestMemberRoleChange(context, ref, member),
  ),
  MemberAction.coOwnerAppoint => (
    icon: switch (member.coOwner) {
      CoOwnerStatus.active => Icons.workspace_premium,
      CoOwnerStatus.passive => Icons.workspace_premium_outlined,
      CoOwnerStatus.none => Icons.badge_outlined,
    },
    label: l10n.coOwnerAction,
    run: () => pickMemberCoOwner(context, ref, member),
  ),
  MemberAction.coOwnerActivate => (
    icon: Icons.military_tech_outlined,
    label: l10n.coOwnerActivate,
    run: () => activateMemberCoOwner(context, ref, member),
  ),
  MemberAction.kioskToggle => (
    icon: member.isKiosk ? Icons.tablet_mac : Icons.tablet_mac_outlined,
    label: member.isKiosk ? l10n.memberUnmakeKiosk : l10n.memberMakeKiosk,
    run: () => toggleMemberKiosk(context, ref, member),
  ),
  MemberAction.kioskSelfRevert => (
    icon: Icons.tablet_mac,
    label: l10n.memberUnmakeKiosk,
    run: () => revertMyKiosk(context, ref, member),
  ),
  MemberAction.pauseOrReactivate => (
    icon: member.status == MemberStatus.paused ? Icons.play_circle_outline : Icons.pause_circle_outline,
    label: member.status == MemberStatus.paused ? l10n.memberReactivate : l10n.memberPause,
    run: () => toggleMemberPaused(context, ref, member),
  ),
  _ => null,
};
