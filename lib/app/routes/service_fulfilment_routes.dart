// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4178 (F4) -- the engagements' routes: the list and one engagement. One
// feature (serviceFulfilment) guards both; the server still decides who acts.
// The engagement is a child of its list: on a large window the list draws it
// beside itself, below it the engagement is a page of its own over the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/list_detail_route.dart';
import '../../features/money/presentation/screens/service_fulfilment_screen.dart';
import '../../features/money/presentation/screens/service_fulfilments_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the serviceFulfilment feature.
List<RouteBase> serviceFulfilmentRoutes(RouteEnv env) {
  final guard = env.guard(
    const RouteAccess(features: [WorkspaceFeature.serviceFulfilment], to: '/money'),
  );
  return [
    GoRoute(
      path: '/money/engagements',
      onExit: leaveRecord,
      redirect: guard,
      builder: (context, state) => const ServiceFulfilmentsScreen(),
      routes: [
        GoRoute(
          path: ':id',
          onExit: leaveRecord,
          redirect: guard,
          pageBuilder: (context, state) => recordPage(context, state, (id) => ServiceFulfilmentScreen(fulfilmentId: id)),
        ),
      ],
    ),
  ];
}
