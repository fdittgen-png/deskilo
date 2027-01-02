// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever decides opens the decisions, with the usual rights of their role; the bell and the links of the overview
// stand there only for somebody whose page they open.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';

/// The roles every business has, as the row of the person says them.
const _roles = {
  'owner': (admin: true, owner: true, coOwner: false),
  'co-owner': (admin: true, owner: false, coOwner: true),
  'administrator': (admin: true, owner: false, coOwner: false),
  'member': (admin: false, owner: false, coOwner: false),
};

/// The app, opened by somebody of [role] in a business that keeps the [rights] of its roles; none kept means the usual ones.
Future<void> _open(WidgetTester tester, String role, {Map<String, Object?> rights = const {}}) async {
  final who = _roles[role]!;
  final repo = FakeWorkspaceRepository.withWorkspace()
    ..myMember = Member(
      id: 'member-1',
      workspaceId: 'ws-1',
      userId: 'user-1',
      isAdmin: who.admin,
      isOwner: who.owner,
      isCoOwner: who.coOwner,
      status: MemberStatus.active,
    );
  repo.workspaces[0] = repo.workspaces[0].copyWith(rolePermissions: rights);
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(overrides: standardTestOverrides(workspace: repo), child: const DeskiloApp()),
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

  for (final role in _roles.keys) {
    testWidgets('no link of the overview leads the $role to a closed page', (tester) async {
      await _open(tester, role);
      final links = ['overview-today-places-plan', 'overview-today-bookings-all', 'shell-events-bell'];
      for (final link in links) {
        GoRouter.of(tester.element(find.byType(ShellBottomBar))).go('/workspace-overview');
        await tester.pumpAndSettle();
        final home = _at(tester);
        final found = find.byKey(ValueKey(link));
        if (found.evaluate().isEmpty) continue;
        await tester.ensureVisible(found);
        await tester.tap(found);
        await tester.pumpAndSettle();
        expect(_at(tester), isNot(home), reason: '$role: $link');
      }
    });
  }
}
