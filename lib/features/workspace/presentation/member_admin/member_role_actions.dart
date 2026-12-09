// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — what a member is in the business: co-owner (0058), admin through the
// validation quorum (0035), paused, a wall-mounted kiosk (0043, 0056), and
// allowed to book a whole level (0050). The server refuses self-setting where
// the rule says so; each action is a no-op when cancelled or unchanged.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../events/providers/event_providers.dart';
import '../../domain/member.dart';
import '../../providers/workspace_providers.dart';
import 'member_command.dart';
import 'member_radio_dialog.dart';

/// After a change to who the member is: the list and my own row reload.
void _reloadMembers(WidgetRef ref) => ref
  ..invalidate(workspaceMembersProvider)
  ..invalidate(myMemberProvider);

/// The kiosk account reverting ITSELF (0056) from its own member row — the
/// same self RPC the Settings tile uses.
Future<void> revertMyKiosk(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  if (await runMemberCommand(
    context,
    message: 'kiosk self-revert failed',
    action: () =>
        ref.read(workspaceRepositoryProvider).unsetMyKiosk(member.workspaceId),
  )) {
    _reloadMembers(ref);
  }
}

/// Picks the member's co-ownership flavor (0058).
Future<void> pickMemberCoOwner(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final l10n = context.l10n;
  final chosen = await showMemberChoice<CoOwnerStatus>(
    context,
    title: (title: l10n.coOwnerAction, anchor: HelpAnchor.membersCoOwnership),
    options: [
      (CoOwnerStatus.none, l10n.coOwnerNone),
      (CoOwnerStatus.active, l10n.coOwnerActive),
      (CoOwnerStatus.passive, l10n.coOwnerPassive),
    ],
    current: member.coOwner,
    keyPrefix: 'co-owner',
  );
  if (chosen == null || chosen == member.coOwner) return;
  if (!context.mounted) return;
  if (await runMemberCommand(
    context,
    message: 'co-owner update failed',
    action: () =>
        ref.read(workspaceRepositoryProvider).setCoOwner(member.id, chosen),
  )) {
    _reloadMembers(ref);
  }
}

/// Promotes a co-owner to FULL owner right now (0058).
Future<void> activateMemberCoOwner(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  if (await runMemberCommand(
    context,
    message: 'co-owner activation failed',
    action: () =>
        ref.read(workspaceRepositoryProvider).activateCoOwner(member.id),
  )) {
    _reloadMembers(ref);
  }
}

Future<void> toggleMemberPaused(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final paused = member.status == MemberStatus.paused;
  if (await runMemberCommand(
    context,
    message: 'member status update failed',
    action: () => ref
        .read(workspaceRepositoryProvider)
        .updateMemberStatus(
          member.id,
          paused ? MemberStatus.active : MemberStatus.paused,
        ),
  )) {
    ref.invalidate(workspaceMembersProvider);
  }
}

/// Flags [member] as a wall-mounted kiosk device — or reverts it (0043,
/// owner-only server-side). Kiosks lock to the plan view and act only through
/// member badges.
Future<void> toggleMemberKiosk(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  if (await runMemberCommand(
    context,
    message: 'kiosk toggle failed',
    action: () => ref
        .read(workspaceRepositoryProvider)
        .setMemberKiosk(member.id, isKiosk: !member.isKiosk),
  )) {
    ref.invalidate(workspaceMembersProvider);
  }
}

/// Whole-level grant (0050): flips can_reserve_level through the admin/owner
/// RPC (server refuses self-setting).
Future<void> toggleMemberLevelPermission(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  if (await runMemberCommand(
    context,
    message: 'level permission toggle failed',
    action: () => ref
        .read(workspaceRepositoryProvider)
        .setMemberLevelPermission(member.id, allowed: !member.canReserveLevel),
  )) {
    ref.invalidate(workspaceMembersProvider);
  }
}

/// Requests promoting or demoting the member's admin flag through the
/// validation quorum (0035): the change is pending until the workspace's
/// validators confirm it.
Future<void> requestMemberRoleChange(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  final makeAdmin = !member.isAdmin;
  if (!await runMemberCommand(
    context,
    message: 'role change request failed',
    action: () => ref
        .read(workspaceRepositoryProvider)
        .requestRoleChange(
          workspace.id,
          memberId: member.id,
          makeAdmin: makeAdmin,
        ),
  )) {
    return;
  }
  ref.invalidate(eventsProvider);
  if (!context.mounted) return;
  AppSnack.success(context, l10n.memberRoleChangeRequested);
}
