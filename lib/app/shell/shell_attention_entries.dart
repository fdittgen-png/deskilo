// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4673 -- "What needs you" (/attention, #1247) in the menu: right after Classes, or first among the destinations
// without them, while the decision surface is on, the feature its route asks.
import 'package:flutter/material.dart';

import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import 'shell_drawer_entries.dart';

/// The menu's entry for what needs the person.
extension AttentionEntry on DrawerEntries {
  /// [destinations] with "What needs you" after Classes, or first, while the decision surface is on.
  List<DrawerEntry> withAttention(List<DrawerEntry> destinations) {
    if (!features.contains(WorkspaceFeature.decisionSurface)) {
      return destinations;
    }
    final at =
        destinations.indexWhere((e) => e.key == 'drawer-nav-classes') + 1;
    return [
      ...destinations.take(at),
      DrawerEntry(
        'drawer-attention',
        Icons.pending_actions_outlined,
        l10n.featureDecisionSurfaceTitle,
        () => go(Routes.attention, push: false),
        route: Routes.attention,
      ),
      ...destinations.skip(at),
    ];
  }
}
