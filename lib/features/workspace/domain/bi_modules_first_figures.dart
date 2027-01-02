// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The analytics modules of the figures the Overview puts first for a kind of business. Each opens the list its number
// comes from, asks for the right that opens it, and is there while the function that keeps the list is on. Pure Dart.
library;

import 'bi_modules.dart';
import 'bi_query.dart';
import 'kpi_first_figures.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// A figure of today keeps no past: there is no earlier period to set it against, and none is read.
const _nowOnly = {BiComparison.none};

/// What is owed on both sides, today's sales, the open quotes, the appointments ahead and the goods to order again.
const firstFigureBiModules = <BiModule>[
  BiModule(
    id: openReceivablesKpiId,
    area: BiArea.finance,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.invoicing},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewFinances},
    comparisons: _nowOnly,
    // the invoices of the customers still to be paid; never the person's own finances
    drill: BiDrill(
      route: '/invoices',
      permission: WorkspacePermission.viewFinances,
      fromTile: true,
      query: {'show': 'open'},
    ),
  ),
  BiModule(
    id: counterTodayKpiId,
    area: BiArea.finance,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.counterReceipts},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewFinances},
    comparisons: _nowOnly,
    drill: BiDrill(route: '/till/receipts', permission: WorkspacePermission.viewFinances, fromTile: true),
  ),
  BiModule(
    id: openQuotesKpiId,
    area: BiArea.finance,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.customerQuotes},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewFinances},
    comparisons: _nowOnly,
    drill: BiDrill(route: '/money/quotes', permission: WorkspacePermission.viewFinances, fromTile: true),
  ),
  BiModule(
    id: openPayablesKpiId,
    area: BiArea.finance,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.purchases},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewFinances},
    comparisons: _nowOnly,
    drill: BiDrill(route: '/money/purchases', permission: WorkspacePermission.viewFinances, fromTile: true),
  ),
  BiModule(
    id: appointmentsAheadKpiId,
    // Beside the passes: a business without places takes appointments too, and has no capacity to show.
    area: BiArea.people,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions, WorkspaceFeature.sessionAppointments},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    comparisons: _nowOnly,
    drill: BiDrill(
      route: '/calendar',
      query: {'board': 'sessions'},
      permission: WorkspacePermission.viewRoster,
      fromTile: true,
    ),
  ),
  BiModule(
    id: stockBelowMinimumKpiId,
    area: BiArea.operations,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.stockManagement, WorkspaceFeature.stockReorder},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewStock},
    comparisons: _nowOnly,
    drill: BiDrill(route: '/stock/reorder', permission: WorkspacePermission.viewStock, fromTile: true),
  ),
];
