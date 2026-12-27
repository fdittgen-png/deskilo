// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The route of the figures of the sites side by side.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/site_figures.dart';
import '../../features/workspace/presentation/screens/site_figures_page.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Opens the figures of the sites to whoever may read at least one of them.
GoRoute siteFiguresRoute(RouteEnv env) => GoRoute(
  path: Routes.siteFigures,
  redirect: env.guard(RouteAccess(when: (c) => openSiteFigures(c.enabledFeatures, c.permissions).isNotEmpty)),
  builder: (context, state) => const SiteFiguresPage(),
);
