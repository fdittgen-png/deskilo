// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists the analytics page opens under itself: the classes of the coming days and the passes that end soon. Each
// asks for the rights and the functions its figure asks for, so whoever sees no figure reaches no list either.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/sessions/presentation/session_analysis_lists_screen.dart';
import '../../features/workspace/domain/bi_modules.dart';
import '../../features/workspace/domain/kpi_classes.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Opens the list of the module [moduleId] to whoever sees its figure, and sends everybody else to the analytics page.
RouteAccess _listAccess(String moduleId) => RouteAccess(
  when: (c) => visibleBiModules(c.enabledFeatures, c.permissions).any((m) => m.id == moduleId),
  to: Routes.bi,
);

/// The routes under `/bi`.
List<RouteBase> analysisListRoutes(RouteEnv env) => [
  GoRoute(
    path: 'classes',
    redirect: env.guard(_listAccess(classPlacesKpiId)),
    builder: (context, state) => const ClassesAheadScreen(),
  ),
  GoRoute(
    path: 'passes',
    redirect: env.guard(_listAccess(passesEndingKpiId)),
    builder: (context, state) => const PassesEndingScreen(),
  ),
];
