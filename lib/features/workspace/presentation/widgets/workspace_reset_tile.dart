// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one row of the danger zone in the workspace's settings.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';

/// The row that starts the reset of the workspace, in the colour of what cannot be undone; [onTap] asks before it acts.
class WorkspaceResetTile extends StatelessWidget {
  const WorkspaceResetTile({required this.enabled, required this.onTap, super.key});

  /// False while another tool of the page is at work.
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = Theme.of(context).colorScheme.error;
    return ListTile(
      key: const Key('workspaceSettingsReset'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.delete_forever_outlined, color: error),
      title: Text(l10n.workspaceResetTitle, style: TextStyle(color: error)),
      subtitle: Text(l10n.workspaceResetSubtitle),
      enabled: enabled,
      onTap: onTap,
    );
  }
}
