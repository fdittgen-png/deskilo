// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever decides opens the decisions, with the usual rights of their role; the bell and the links of the overview
// stand there only for somebody whose page they open.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/closed_page_notice.dart';
import 'package:deskilo/app/decisions_access.dart';
import 'package:deskilo/app/route_access.dart' show RouteRefusal;
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/features/workspace/application/grant_member_essentials.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';

/// The pages that turned the person away, for a right they have not.
class _Refusals extends ClosedPageNotices {
  int count = 0;

  @override
  void hold(RouteRefusal reason, {WorkspaceFeature? feature}) {
    if (reason == RouteRefusal.notOpen) count++;
    super.hold(reason, feature: feature);
  }
}

/// The roles every business has, as the row of the person says them.
const _roles = {
  'owner': (admin: true, owner: true, coOwner: false),
  'co-owner': (admin: true, owner: false, coOwner: true),
  'administrator': (admin: true, owner: false, coOwner: false),
  'member': (admin: false, owner: false, coOwner: false),
};

/// The app, opened by somebody of [role] in a business that keeps the [rights] of its roles; none kept means the usual ones.
/// With [everything] every function is on. What turns the person away stands in [refused].
Future<void> _open(
  WidgetTester tester,
  String role, {
  Map<String, Object?> rights = const {},
  bool everything = false,
  _Refusals? refused,
}) async {
  final who = _roles[role]!;
  final repo = FakeWorkspaceRepository.withWorkspace()
    ..myMember = Member(
      id: 'member-1',
      workspaceId: 'ws-1',
      userId: 'user-1',
      isAdmin: who.admin,
      isOwner: who.owner,
      coOwner: who.coOwner ? CoOwnerStatus.active : CoOwnerStatus.none,
      status: MemberStatus.active,
    );
  repo.workspaces[0] = repo.workspaces[0].copyWith(rolePermissions: rights);
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: repo),
        if (everything) enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        if (refused != null) closedPageNoticesProvider.overrideWithValue(refused),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// The address the app stands at.
String _at(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(ShellBottomBar))).state.uri.path;

void main() {
  testWidgets('an administrator with the usual rights opens the decisions from the bell', (tester) async {
    await _open(tester, 'administrator');
    await tester.tap(find.byKey(const ValueKey('shell-events-bell')));
    await tester.pumpAndSettle();
    expect(_at(tester), '/events');
    expect(find.text('No events yet.'), findsOneWidget);
  });

  testWidgets('an administrator who opens the calendar finds the decisions there', (tester) async {
    await _open(tester, 'administrator', rights: {
      'admin': ['manageMembers', 'useMessages', 'viewCalendar'],
    });
    await tester.tap(find.byKey(const ValueKey('shell-events-bell')));
    await tester.pumpAndSettle();
    expect(_at(tester), isNot('/events'));
  });

  testWidgets('a member who decides nothing and has no messages sees no bell', (tester) async {
    await _open(tester, 'member');
    expect(find.byKey(const ValueKey('shell-events-bell')), findsNothing);
  });

  for (final came in [true, false]) {
    testWidgets('a member without messages ${came ? 'reads what was decided on their own request' : 'is led to their start page'}', (tester) async {
      await _open(tester, 'member');
      final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      if (came) container.read(askedThereProvider.notifier).came('ws-1');
      container.read(routerProvider).go('/events');
      await tester.pumpAndSettle();
      final at = container.read(routerProvider).state.uri.path;
      expect(at, came ? '/events' : isNot('/events'));
      expect(find.byKey(const ValueKey('shell-events-bell')), findsNothing);
    });
  }

  for (final role in _roles.keys) {
    testWidgets('no link of the overview leads the $role to a closed page', (tester) async {
      final refused = _Refusals();
      addTearDown(refused.dispose);
      await _open(
        tester,
        role,
        everything: true,
        refused: refused,
        rights: {'member': [for (final right in memberEssentials) right.wireName]},
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      final links = find.descendant(
        of: find.byType(WorkspaceOverviewScreen),
        matching: find.byWidgetPredicate((w) => switch (w) {
          ListTile(:final onTap) => onTap != null,
          ButtonStyleButton(:final onPressed) => onPressed != null,
          _ => false,
        }),
      );
      // The overview, as somebody who comes back to it finds it.
      Future<int> back() async {
        container.read(routerProvider).go('/workspace-overview');
        await tester.pumpAndSettle();
        return links.evaluate().length;
      }

      final count = await back();
      expect(count, greaterThan(0), reason: 'the overview has something to press');
      for (var i = 0; i < count; i++) {
        if (await back() <= i) break;
        final name = '${links.at(i).evaluate().single.widget.key}';
        final before = refused.count;
        await tester.ensureVisible(links.at(i));
        await tester.tap(links.at(i), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(refused.count, before, reason: '$role: $name');
      }
      final bell = find.byKey(const ValueKey('shell-events-bell'));
      await back();
      if (bell.evaluate().isNotEmpty) {
        final before = refused.count;
        await tester.tap(bell);
        await tester.pumpAndSettle();
        expect(refused.count, before, reason: '$role: the bell');
      }
    });
  }
}
