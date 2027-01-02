// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S1) -- the projects' routes, in Sales beside the quotes and the
// orders: the list and one project, a child of its list (beside it on a large
// window, a page of its own over it below that). Standalone invoicing guards
// both, as it guards the drafts a project's entries make; the server still
// decides who acts. A project's schedule is a page over it, under its own
// feature. `/projects`, the address the guide named before, leads to the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../features/projects/presentation/member_time_screen.dart';
import '../../features/projects/presentation/project_record_screen.dart';
import '../../features/projects/presentation/project_schedule_screen.dart';
import '../../features/projects/presentation/projects_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../route_access.dart';
import '../route_env.dart';

/// The id of a project in its address.
const _idParam = 'id';

/// Routes of the projects, under standalone invoicing.
List<RouteBase> projectRoutes(RouteEnv env) {
  final guard = env.guard(
    const RouteAccess(features: [WorkspaceFeature.standaloneInvoicing], to: '/money'),
  );
  return [
    GoRoute(
      path: Routes.moneyProjects,
      onExit: leaveRecord,
      redirect: guard,
      builder: (context, state) => ProjectsScreen(addFirst: Routes.asksNew(state.uri)),
      routes: [
        GoRoute(
          path: ':$_idParam',
          onExit: leaveRecord,
          redirect: guard,
          pageBuilder: (context, state) => recordPage(context, state, (id) => ProjectRecordScreen(projectId: id)),
          routes: [
            GoRoute(
              path: 'schedule',
              redirect: env.guard(
                const RouteAccess(features: [WorkspaceFeature.projectSchedule], to: Routes.moneyProjects),
              ),
              builder: (context, state) => ProjectScheduleScreen(projectId: state.pathParameters[_idParam]!),
            ),
          ],
        ),
      ],
    ),
    // a member's own time is no page of Sales: who records it need not see one
    GoRoute(
      path: Routes.memberTime,
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.projectTime],
          permission: WorkspacePermission.recordProjectTime,
        ),
      ),
      builder: (context, state) => const MemberTimeScreen(),
    ),
    GoRoute(path: '/projects', redirect: (context, state) => Routes.moneyProjects),
  ];
}
