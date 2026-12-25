// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The analytics modules of a business that gives classes. Each opens the list it is counted from, and asks for the
// right that opens it. Pure Dart.
library;

import 'bi_modules.dart';
import 'bi_query.dart';
import 'kpi_classes.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// The lengths of period the figures on the classes held answer: an exact interval, so a week too.
const _heldGrains = {BiGrain.week, BiGrain.month, BiGrain.quarter, BiGrain.year};

/// How the classes held are cut: the names of the server.
const _heldCuts = {'service', 'room', 'weekday', 'hour', biTeacherDimension};

/// The places booked in the coming days, the passes that end soon, and how full the classes held were.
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
  BiModule(
    id: fillRateKpiId,
    area: BiArea.capacity,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    grains: _heldGrains,
    groupings: _heldCuts,
  ),
  BiModule(
    id: attendanceKpiId,
    area: BiArea.capacity,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    grains: _heldGrains,
    groupings: _heldCuts,
  ),
  BiModule(
    id: noShowsKpiId,
    area: BiArea.capacity,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    grains: _heldGrains,
    groupings: _heldCuts,
  ),
  BiModule(
    id: lateCancellationsKpiId,
    area: BiArea.capacity,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    grains: _heldGrains,
    groupings: _heldCuts,
  ),
  BiModule(
    id: waitingLengthKpiId,
    area: BiArea.capacity,
    feature: WorkspaceFeature.workspaceOverview,
    alsoRequires: {WorkspaceFeature.sessions},
    permissions: {WorkspacePermission.viewAnalytics, WorkspacePermission.viewRoster},
    grains: _heldGrains,
    groupings: _heldCuts,
  ),
];
