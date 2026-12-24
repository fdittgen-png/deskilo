// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The analytics modules of a business that gives classes. Each opens the list it is counted from, and asks for the
// right that opens it. Pure Dart.
library;

import 'bi_modules.dart';
import 'kpi_classes.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// The places booked in the coming days, and the passes that end soon.
const classBiModules = <BiModule>[
  BiModule(
    id: classPlacesKpiId,
    area: BiArea.capacity,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    drill: BiDrill(route: '/bi/classes', permission: WorkspacePermission.viewRoster, fromTile: true),
  ),
  BiModule(
    id: passesEndingKpiId,
    area: BiArea.people,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.manageServices},
    drill: BiDrill(route: '/bi/passes', permission: WorkspacePermission.manageServices, fromTile: true),
  ),
];
