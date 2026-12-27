// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two figures over the projects on the analysis page: the hours worked, and what the invoices leave over the costs.
// Each stands only for a person with every right the server asks for it: one who may not see the margin sees the hours, and
// nothing that says there is a margin.
//
// Pure Dart.
library;

import 'bi_modules.dart';
import 'kpi_projects.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// The list of the projects. It has no filter by days, so the months of the page stay behind.
const _projects = BiDrill(route: '/money/projects', permission: WorkspacePermission.issueInvoices);

/// The hours, then the margin.
const projectBiModules = <BiModule>[
  BiModule(
    id: projectHoursKpiId,
    area: BiArea.projects,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.standaloneInvoicing},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.issueInvoices},
    drill: _projects,
  ),
  BiModule(
    id: projectMarginKpiId,
    area: BiArea.projects,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.standaloneInvoicing},
    permissions: {
      WorkspacePermission.viewAnalytics,
      WorkspacePermission.viewFinances,
      WorkspacePermission.issueInvoices,
      WorkspacePermission.managePurchases,
    },
    drill: _projects,
  ),
];
