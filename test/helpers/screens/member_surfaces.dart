// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two surfaces that offer actions for one member, the sheet of the members' list and the member's page, pumped for
// any viewer against any member, and read back as action ids: the same id for the same action on both.
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/workspace/application/member_admin_commands.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/members_screen.dart';
import 'package:deskilo/features/workspace/providers/member_admin_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../mock_providers.dart';
import '../pump_app.dart';

/// Who looks: their standing and, for a delegate, the one right the business gave its members.
enum SurfaceViewer {
  owner,
  coOwner,
  admin,

  /// An administrator whose role the business took every right from.
  adminWithoutRights,
  manageMembers(WorkspacePermission.manageMembers),
  manageReservations(WorkspacePermission.manageReservations),
  manageServices(WorkspacePermission.manageServices),
  operateKiosk(WorkspacePermission.operateKiosk),
  manageRoles(WorkspacePermission.manageRoles),
  viewFinances(WorkspacePermission.viewFinances),
  member;

  const SurfaceViewer([this.right]);

  /// The one right a delegate holds; null for whoever stands on a role alone.
  final WorkspacePermission? right;
}

/// Whom the viewer looks at; [self] is the viewer's own record, [selfKiosk] the same while the account is a terminal.
enum SurfaceSubject {
  pending,
  active,
  paused,
  exited,
  kiosk,
  managed,
  owner,
  coOwner,

  /// Named co-owner, and not active yet.
  appointed,
  self,
  selfKiosk;

  /// Whether the record is the viewer's own.
  bool get isSelf => this == self || this == selfKiosk;
}

/// The two places that offer actions for a member.
enum SurfaceOf { sheet, page }

/// The switches that decide on an action, by the name the business stores them under.
const surfaceSwitches = [
  'memberReports',
  'memberNotifications',
  'services',
  'levelBooking',
  'kioskMode',
  'coOwner',
  'roleAssignment',
  'priceNegotiations',
  'qrBadges',
];

/// The id of each action by the key it is drawn under on the sheet.
const sheetActionKeys = {
  'members-action-approve': 'approveJoin',
  'members-action-reject-join': 'rejectJoin',
  'members-action-send-agreement': 'agreement',
  'members-action-messages-action': 'message',
  'members-action-consumption-add-for-member': 'service',
  'members-action-subscription-label': 'subscription',
  'members-action-overage-policy-label': 'overage',
  'members-action-reservation-limit-label': 'reservationLimit',
  'members-action-simultaneous-limit-label': 'simultaneousLimit',
  'members-action-level-permission-allowed': 'levelPermission',
  'members-action-badges-tooltip': 'badges',
  'members-action-roles-add': 'addRole',
  'members-action-make-member': 'makeAdminOrMember',
  'members-action-co-owner-action': 'coOwnerAppoint',
  'members-action-co-owner-activate': 'coOwnerActivate',
  'members-action-unmake-kiosk': 'kioskToggle',
  'members-action-unmake-kiosk-2': 'kioskSelfRevert',
  'members-action-reactivate': 'pauseOrReactivate',
  'member-negotiation-$_subjectId': 'negotiation',
  'member-negotiation-$_viewerId': 'negotiation',
  'member-employment-tile-portal-employed': 'employment',
};

/// The id of each action by the key it is drawn under on the page.
const pageActionKeys = {
  'member-page-approve': 'approveJoin',
  'member-page-reject': 'rejectJoin',
  'member-page-action-agreement': 'agreement',
  'member-page-action-message': 'message',
  'member-page-action-service': 'service',
  'member-page-subscription': 'subscription',
  'member-page-overage': 'overage',
  'member-page-reservation-limit': 'reservationLimit',
  'member-page-simultaneous': 'simultaneousLimit',
  'member-page-level': 'levelPermission',
  'member-page-badges': 'badges',
  'member-roles-add': 'addRole',
  'member-page-role': 'makeAdminOrMember',
  'member-page-coowner': 'coOwnerAppoint',
  'member-page-coowner-activate': 'coOwnerActivate',
  'member-page-kiosk': 'kioskToggle',
  'member-page-kiosk-self': 'kioskSelfRevert',
  'member-page-pause': 'pauseOrReactivate',
  'member-negotiation-$_subjectId': 'negotiation',
  'member-negotiation-$_viewerId': 'negotiation',
  'member-page-hand-over': 'handOver',
  'member-page-action-email': 'email',
  'member-page-home-site': 'homeSite',
  'member-page-customer-capacity': 'customerCapacity',
};

const _viewerId = 'member-1';
const _subjectId = 'member-2';

/// The member record of [viewer]; [kiosk] for an account that is a terminal.
Member viewerRecord(SurfaceViewer viewer, {bool kiosk = false}) => Member(
  id: _viewerId,
  workspaceId: 'ws-1',
  userId: 'user-1',
  isAdmin: switch (viewer) {
    SurfaceViewer.owner || SurfaceViewer.coOwner || SurfaceViewer.admin || SurfaceViewer.adminWithoutRights => true,
    _ => false,
  },
  isOwner: viewer == SurfaceViewer.owner,
  isKiosk: kiosk,
  coOwner: viewer == SurfaceViewer.coOwner ? CoOwnerStatus.active : CoOwnerStatus.none,
  status: MemberStatus.active,
);

/// The member record of [subject], another person than the viewer.
Member subjectRecord(SurfaceSubject subject) => Member(
  id: _subjectId,
  workspaceId: 'ws-1',
  userId: subject == SurfaceSubject.managed ? '' : 'user-2',
  isAdmin: subject == SurfaceSubject.owner || subject == SurfaceSubject.coOwner,
  isOwner: subject == SurfaceSubject.owner,
  isKiosk: subject == SurfaceSubject.kiosk,
  coOwner: switch (subject) {
    SurfaceSubject.coOwner => CoOwnerStatus.active,
    SurfaceSubject.appointed => CoOwnerStatus.passive,
    _ => CoOwnerStatus.none,
  },
  status: switch (subject) {
    SurfaceSubject.pending => MemberStatus.pending,
    SurfaceSubject.paused => MemberStatus.paused,
    SurfaceSubject.exited => MemberStatus.exited,
    _ => MemberStatus.active,
  },
);

/// Pumps [surface] for [viewer] against [subject] with every switch of [surfaceSwitches] on but those of [off];
/// [commands] stands in for the writes.
Future<FakeWorkspaceRepository> pumpSurface(
  WidgetTester tester,
  SurfaceOf surface,
  SurfaceViewer viewer,
  SurfaceSubject subject, {
  Set<String> off = const {},
  MemberAdminCommands? commands,
}) async {
  tester.view.physicalSize = const Size(800, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace =
      FakeWorkspaceRepository.withWorkspace(
          featureFlags: {
            for (final name in surfaceSwitches) name: !off.contains(name),
            'memberPage': surface == SurfaceOf.page,
            'multiSite': true,
          },
        )
        ..myMember = viewerRecord(viewer, kiosk: subject == SurfaceSubject.selfKiosk)
        ..memberNames = {_viewerId: 'Flo', _subjectId: 'Ana'}
        ..memberEmails = {_subjectId: 'ana@example.org'};
  if (!subject.isSelf) workspace.otherMembers.add(subjectRecord(subject));
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    rolePermissions: {
      ...everydayMatrix(),
      if (viewer.right case final right?) 'member': [right.wireName],
      if (viewer == SurfaceViewer.adminWithoutRights) 'admin': const <String>[],
    },
  );
  await tester.pumpWidget(const SizedBox.shrink());
  // An action that leads to a page of its own arrives on an empty one.
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => surface == SurfaceOf.page
            ? MemberPage(memberId: subject.isSelf ? _viewerId : _subjectId)
            : const MembersScreen(),
      ),
    ],
    errorBuilder: (_, _) => const SizedBox.shrink(),
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      if (commands != null) memberAdminCommandsProvider.overrideWithValue(commands),
    ],
  );
  await tester.pumpAndSettle();
  if (surface == SurfaceOf.sheet) {
    await tester.tap(find.text(subject.isSelf ? 'Flo' : 'Ana').first);
    await tester.pumpAndSettle();
  }
  return workspace;
}

/// The ids of the actions [surface] shows now.
Set<String> actionsShown(WidgetTester tester, SurfaceOf surface) => {
  for (final MapEntry(:key, :value) in (surface == SurfaceOf.page ? pageActionKeys : sheetActionKeys).entries)
    if (find.byWidgetPredicate((w) => w.key == ValueKey<String>(key)).evaluate().isNotEmpty) value,
};

/// What [surface] offers every viewer against every member, one line for each action and each group of viewers it is
/// offered to for the same members.
Future<List<String>> surfaceTable(WidgetTester tester, SurfaceOf surface, {Set<String> off = const {}}) async {
  final offered = <String, Map<SurfaceViewer, List<String>>>{};
  for (final viewer in SurfaceViewer.values) {
    for (final subject in SurfaceSubject.values) {
      await pumpSurface(tester, surface, viewer, subject, off: off);
      for (final action in actionsShown(tester, surface)) {
        ((offered[action] ??= {})[viewer] ??= []).add(subject.name);
      }
    }
  }
  final ids = {...(surface == SurfaceOf.page ? pageActionKeys : sheetActionKeys).values};
  return [
    for (final id in ids) ..._linesOf(id, offered[id] ?? const {}),
  ];
}

/// The lines of the action [id]: the viewers who share the same members stand together.
List<String> _linesOf(String id, Map<SurfaceViewer, List<String>> offered) {
  final groups = <String, List<String>>{};
  for (final MapEntry(:key, :value) in offered.entries) {
    (groups[value.join(' ')] ??= []).add(key.name);
  }
  return [
    for (final MapEntry(key: members, value: viewers) in groups.entries) '$id | ${viewers.length == SurfaceViewer.values.length ? 'everybody' : viewers.join(' ')} | $members',
  ];
}

/// What disappears for [viewer] against [subject] on [surface] when one switch alone is off, one line for each switch.
Future<List<String>> switchTable(
  WidgetTester tester,
  SurfaceOf surface,
  SurfaceViewer viewer,
  SurfaceSubject subject,
) async {
  await pumpSurface(tester, surface, viewer, subject);
  final all = actionsShown(tester, surface);
  final lines = <String>[];
  for (final name in surfaceSwitches) {
    await pumpSurface(tester, surface, viewer, subject, off: {name});
    final now = actionsShown(tester, surface);
    lines.add('$name | -${all.difference(now).join(' -')} | +${now.difference(all).join(' +')}');
  }
  return lines;
}
