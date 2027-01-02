// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where somebody is let in: that the members of the business may not book yet, with one press that lets them. The same
// press stands in the setup step about what members may do.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/grant_member_essentials.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';

/// Lets the members of a business book, from wherever that is offered.
class MembersBookGiver {
  const MembersBookGiver(this._ref);

  final WidgetRef _ref;

  /// Gives the members of [workspaceId] the everyday rights and says so; a failure is said too.
  Future<void> give(BuildContext context, String workspaceId) async {
    final l10n = context.l10n;
    final saves = SavedTables(_ref, const ['workspaces']);
    final ok = await runGuarded(
      context,
      domain: 'workspace',
      message: 'giving the members the everyday rights failed',
      errorText: l10n.setupRightsApplyFailed,
      action: () => _ref.read(memberEssentialsGrantProvider).grant(workspaceId),
    );
    // The matrix lives on the workspace row: the chain root reads it again
    // whether or not every permission made it.
    unawaited(saves.refresh());
    if (ok && context.mounted) AppSnack.success(context, l10n.readinessGrantMembersDone);
  }
}

/// Says that members cannot book yet; nothing where they can, and nothing in a business without anything to book.
class MembersCannotBookNote extends ConsumerStatefulWidget {
  const MembersCannotBookNote({super.key});

  @override
  ConsumerState<MembersCannotBookNote> createState() => _MembersCannotBookNoteState();
}

class _MembersCannotBookNoteState extends ConsumerState<MembersCannotBookNote> {
  /// Whether the rights are being given; the button rests meanwhile.
  bool _busy = false;

  Future<void> _give(String workspaceId) async {
    setState(() => _busy = true);
    await MembersBookGiver(ref).give(context, workspaceId);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(currentWorkspaceProvider).settled;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final books = features.contains(WorkspaceFeature.placeBooking) || features.contains(WorkspaceFeature.sessions);
    if (workspace == null ||
        !books ||
        permissionsForRole(PermissionRole.member, workspace).contains(WorkspacePermission.makeReservations)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final gives = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageRoles);
    return Padding(
      key: const ValueKey('members-cannot-book'),
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.membersCannotBookYet, style: Theme.of(context).textTheme.bodySmall),
          if (gives)
            TextButton(
              key: const ValueKey('members-cannot-book-give'),
              onPressed: _busy ? null : () => _give(workspace.id),
              child: Text(l10n.readinessGrantMembers),
            )
          else
            Text(l10n.membersCannotBookAsk, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
