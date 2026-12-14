// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4836 -- who sees the studio's pages in the menu: the business gives classes and appointments, and the person reads
// the rosters or keeps the studio. For that person the classes to book are a page of the studio too, named by what
// they do ("Book a class"), in the menu, the breadcrumb and the page's own bar alike.
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';

/// Whether the studio's group shows for a person with [permissions] in a business with [features] on.
bool studioPagesShown(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) =>
    features.contains(WorkspaceFeature.sessions) &&
    (permissions.contains(WorkspacePermission.viewRoster) ||
        permissions.contains(WorkspacePermission.manageServices));
