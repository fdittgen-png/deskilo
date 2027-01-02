// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: one page per member and managed profiles.
// A route is one GoRoute and its RouteAccess here; router.dart only composes
// the lists.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../features/members/presentation/screens/managed_profile_screen.dart';
import '../../features/members/presentation/screens/member_page.dart';
import '../../features/members/presentation/screens/privacy_admin_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/screens/members_screen.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../client_record_disposal_link.dart';
import '../client_record_disposal_page.dart';
import '../desk_members/employees_desk.dart';
import '../desk_members/first_plan_field.dart';
import '../desk_members/member_record.dart';
import '../desk_members/members_desk.dart';
import '../desk_members/plans_desk.dart';
import '../desk_members/privacy_desk.dart';
import '../desk_members/stuck_decisions_notice.dart';
import '../desk_members/unchosen_plans_notice.dart';
import '../route_access.dart';
import '../route_env.dart';
import 'whatsapp_group_route.dart';

/// The employees, and one of them at an address of its own.
GoRoute _employeesRoute(RouteEnv env) => GoRoute(
  path: Routes.membersEmployees,
  onExit: leaveRecord,
  redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.employees])),
  builder: (context, state) => const EmployeesScreen(),
  routes: [
    GoRoute(
      path: ':id',
      onExit: leaveRecord,
      pageBuilder: (context, state) => recordPage(context, state, (id) => EmployeeRecord(memberId: id)),
    ),
  ],
);

/// Routes of the members feature.
List<RouteBase> membersRoutes(RouteEnv env) {
  return [
    whatsappGroupRoute(env),
    // #825 — one page per member.
    GoRoute(
      path: '/member/:memberId',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.memberPage],
          to: '/directory',
        ),
      ),
      builder: (context, state) =>
          MemberPage(memberId: state.pathParameters['memberId'] ?? ''),
    ),
    // #887 — create or edit a managed member's identity.
    GoRoute(
      path: '/members/managed',
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.managedProfiles],
          to: '/members',
        ),
      ),
      builder: (context, state) =>
          Consumer(
            builder: (context, ref, _) => ManagedProfileScreen(
              memberId: state.uri.queryParameters['member'],
              planField: ref.watch(asksFirstPlanProvider)
                  ? (share, onChanged) =>
                        FirstPlanField(share: share, onChanged: onChanged)
                  : null,
              waitingPlan: waitingFirstPlan,
            ),
          ),
    ),
    // #3278 — the personal data admin: rights requests and privacy incidents.
    GoRoute(
      path: '/members/privacy',
      onExit: leaveRecord,
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.memberDataExport],
          to: '/settings',
        ),
      ),
      builder: (context, state) => PrivacyAdminScreen(
        desk: (space) => PrivacyDesk(space: space),
        notice: const ClientRecordDisposalLink(),
      ),
      // #3628 — a request's address: beside the table on a large window,
      // its card as a page otherwise.
      routes: [
        GoRoute(
          path: ':id',
          onExit: leaveRecord,
          pageBuilder: (context, state) => recordPage(
            context,
            state,
            (id) => PrivacyRequestRecord(requestId: id),
          ),
        ),
      ],
    ),
    // The disposal of client records: a page of its own, two parts below the members, so that neither a member's
    // address nor a rights request's ever takes it.
    GoRoute(
      path: Routes.membersRecordDisposal,
      redirect: env.guard(
        const RouteAccess(
          features: [WorkspaceFeature.clientRecords],
          permission: WorkspacePermission.administerClientRecords,
        ),
      ),
      builder: (context, state) => const ClientRecordDisposalPage(),
    ),
    // The employees and one of them, before the members' own ':id' for the same reason.
    _employeesRoute(env),
    // #3618 — the plans: the fee bands with their members, a plan beside
    // the table on a large window, a page otherwise. Before '/members', so
    // its ':id' never takes 'plans'.
    GoRoute(
      path: plansPath,
      onExit: leaveRecord,
      // The plans are the fee bands: money, as Pricing & packages is.
      redirect: env.guard(
        const RouteAccess(
          permission: WorkspacePermission.manageMembers,
          bypass: RoleBypass.administrator,
          features: [WorkspaceFeature.moneyTab],
          to: membersPath,
        ),
      ),
      builder: (context, state) => const PlansScreen(),
      routes: [
        GoRoute(
          path: ':id',
          onExit: leaveRecord,
          pageBuilder: (context, state) =>
              recordPage(context, state, (id) => PlanRecord(bandId: id)),
        ),
      ],
    ),
    GoRoute(
      path: membersPath,
      onExit: leaveRecord,
      // Admins reach member management too (0044: they set reservation
      // limits and issue badges); owner-only controls gate inside.
      redirect: env.guard(_membersAccess),
      builder: (context, state) => MembersScreen(
        desk: const MembersDesk(),
        notice: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [StuckDecisionsNotice(), UnchosenPlansNotice(), ClientRecordDisposalLink()],
        ),
        deskActions: [
          Consumer(
            builder: (context, ref, _) =>
                ref
                    .watch(enabledFeaturesSyncProvider)
                    .contains(WorkspaceFeature.moneyTab)
                ? TextButton(
                    key: const ValueKey('members-plans'),
                    onPressed: () => context.go(plansPath),
                    child: Text(context.l10n.membersPlansTitle),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      // #3618 — a member's address: beside the table on a large window,
      // the member with their tabs as a page otherwise.
      routes: [
        GoRoute(
          path: ':id',
          onExit: leaveRecord,
          pageBuilder: (context, state) =>
              recordPage(context, state, (id) => MemberRecord(memberId: id)),
        ),
      ],
    ),
  ];
}

/// Who reaches the members and the plans.
const _membersAccess = RouteAccess(
  permission: WorkspacePermission.manageMembers,
  bypass: RoleBypass.administrator,
);
