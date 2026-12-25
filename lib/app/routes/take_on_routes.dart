// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address of "Bring data from a file", under the Master data page; router.dart composes the list.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/take_on/presentation/take_on_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';
import '../take_on_wiring.dart';

/// Who may bring data from a file: whoever may bring at least one kind, while the function is on.
@visibleForTesting
final takeOnAccess = RouteAccess(
  features: const [WorkspaceFeature.dataTakeOn],
  when: (c) => takeOnKindsFor(c.enabledFeatures, c.permissions).isNotEmpty,
  to: Routes.settingsMasterData,
);

/// The routes of the feature take_on.
List<RouteBase> takeOnRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.takeOn,
    redirect: env.guard(takeOnAccess),
    builder: (context, state) => const TakeOnScreen(),
  ),
];
