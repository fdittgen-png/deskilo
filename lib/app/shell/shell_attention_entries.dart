// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4673 -- "What needs you" (/attention, #1247) in the menu: right after the main activities (#4620), while the
// decision surface is on, the feature its route asks.
import 'package:flutter/material.dart';

import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import 'shell_drawer_entries.dart';

/// The menu's entry for what needs the person.
extension AttentionEntry on DrawerEntries {
  /// [main] (the main activities) followed by "What needs you", while the decision surface is on.
  List<DrawerEntry> withAttention(List<DrawerEntry> main) => [
    ...main,
    if (features.contains(WorkspaceFeature.decisionSurface))
      DrawerEntry(
        'drawer-attention',
        Icons.pending_actions_outlined,
        l10n.featureDecisionSurfaceTitle,
        () => go(Routes.attention, push: false),
        route: Routes.attention,
      ),
  ];
}
