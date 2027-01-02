// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Under "Visible to" of a document: that the people chosen do not open the page of the documents yet, because their role
// lacks the right to it, and where that is changed.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_document.dart' show DocumentAudience;
import '../../domain/workspace_permission.dart';
import '../screens/roles_screen_labels.dart';

/// Whether the members of [workspace] do not open the documents, although a document is for [minRole], all of them.
bool documentsClosedToMembers(Workspace? workspace, String minRole) {
  if (workspace == null || minRole != DocumentAudience.member.wire) return false;
  final held = permissionsForRole(PermissionRole.member, workspace);
  return !held.contains(WorkspacePermission.viewDocuments) && !held.contains(WorkspacePermission.manageDocuments);
}

/// The note for a document of [workspace] that is for [minRole]; nothing where everybody chosen can open it.
class DocumentAudienceNote extends StatelessWidget {
  const DocumentAudienceNote({required this.workspace, required this.minRole, super.key});

  final Workspace? workspace;
  final String minRole;

  @override
  Widget build(BuildContext context) {
    if (!documentsClosedToMembers(workspace, minRole)) return const SizedBox.shrink();
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Text(
        l10n.documentsMembersLackRight(permissionLabel(l10n, WorkspacePermission.viewDocuments)),
        key: const ValueKey('document-audience-note'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
