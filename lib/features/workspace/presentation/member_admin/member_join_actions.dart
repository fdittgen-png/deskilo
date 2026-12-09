// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — a member's admission and their badges: a pending membership decided
// (0052), on the account it was asked from, and the badges they hold managed
// (0043, 0046, 0055).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/member.dart';
import '../../providers/member_admin_providers.dart';
import '../../providers/workspace_application_providers.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/application_comment_dialog.dart';
import '../widgets/badge_manager_dialog.dart';
import 'member_command.dart';

/// New-member decision (0052): activates or exits a pending
/// membership through the admin/owner RPC.
Future<void> decideMemberJoin(
  BuildContext context,
  WidgetRef ref,
  Member member, {
  required bool approve,
}) async {
  final account = ref.read(authStateProvider).value;
  if (account == null) return;
  final comment = approve
      ? ''
      : await showAppDialog<String>(
          context: context,
          builder: (_) => const ApplicationCommentDialog(),
        );
  if (comment == null ||
      !context.mounted ||
      ref.read(authStateProvider).value != account) {
    return;
  }
  if (!await runMemberCommand(
    context,
    message: 'member join decision failed',
    action: () => ref
        .read(memberAdminCommandsProvider)
        .decideJoin(
          member,
          approve: approve,
          comment: comment,
          account: account,
        ),
  )) {
    return;
  }
  if (!context.mounted || ref.read(authStateProvider).value != account) return;
  ref
    ..invalidate(workspaceMembersProvider)
    ..invalidate(workspaceApplicationsProvider);
}

/// Badge manager of one member (0043): the active/revoked badge list
/// with revoke buttons, and "New badge" which mints one and swaps the
/// dialog to the ONE-TIME QR of the raw token.
Future<void> showMemberBadgesDialog(
  BuildContext context,
  WidgetRef ref,
  Member member,
  String name,
) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return;
  await showAppDialog<void>(
    context: context,
    builder: (context) => BadgeManagerDialog(
      workspaceId: workspace.id,
      memberId: member.id,
      name: name,
      l10n: l10n,
      // Admin operations (0043/0046) — the member's Settings entry
      // injects the self-service RPCs instead (0053).
      issue: () => ref
          .read(memberAdminCommandsProvider)
          .badges
          .issueMemberBadge(workspace.id, member.id),
      registerNfc: (uid) => ref
          .read(memberAdminCommandsProvider)
          .badges
          .registerNfcBadge(workspace.id, member.id, uid: uid),
      revoke: (badgeId) => ref
          .read(memberAdminCommandsProvider)
          .badges
          .revokeMemberBadge(badgeId),
      // Deletion is one shared RPC: the server allows the badge's own
      // member or an admin (0055).
      delete: (badgeId) => ref
          .read(memberAdminCommandsProvider)
          .badges
          .deleteRevokedBadge(badgeId),
    ),
  );
}
