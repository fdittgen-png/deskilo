// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The icon of the business, chosen where the business is described and offered in its setup: a picture, or letters on a
// colour. Nothing is asked for: without a choice it is the first letters of the name.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import 'emblem_editor.dart';
import 'symbol_editor.dart';
import 'workspace_avatar.dart';

/// The row that shows the icon of the business that is open and opens its choice; nothing for whoever may not change it.
class BusinessIconTile extends ConsumerWidget {
  const BusinessIconTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null || !ref.watch(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return ListTile(
      key: const ValueKey('business-icon-tile'),
      contentPadding: EdgeInsets.zero,
      leading: WorkspaceAvatar(workspace: workspace),
      title: Text(l10n.businessIconTitle),
      subtitle: Text(l10n.businessIconHint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showScopedFormSheet(
        context,
        (ref) => AppFormSheet(
          title: l10n.businessIconTitle,
          // each part saves itself, so the button only leaves
          submitLabel: l10n.commonDone,
          submitKey: const ValueKey('business-icon-done'),
          onSubmit: () async => null,
          builder: (context, refresh) => [BusinessIconEditor(workspaceId: workspace.id)],
        ),
      ),
    );
  }
}

/// The picture first, then the letters it stands before.
class BusinessIconEditor extends StatelessWidget {
  const BusinessIconEditor({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      EmblemEditor(workspaceId: workspaceId),
      const SizedBox(height: AppSpacing.lg),
      SymbolEditor(workspaceId: workspaceId),
    ],
  );
}
