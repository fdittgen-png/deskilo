// SPDX-License-Identifier: AGPL-3.0-or-later
//
// App-start validation per role (#87): the app must reach the shell for
// every role defined on the workspace membership (owner / admin / worker),
// showing exactly the affordances that role grants (spec §2).
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/core/ui/app_tab_bar.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';
import '../helpers/navigation.dart';
import '../helpers/settings_sections.dart';

Member member({required bool isAdmin, required bool isOwner}) => Member(
      id: 'member-1',
      workspaceId: 'ws-1',
      userId: 'user-1',
      isAdmin: isAdmin,
      isOwner: isOwner,
      status: MemberStatus.active,
    );

Future<void> bootAs(
  WidgetTester tester, {
  required bool isAdmin,
  required bool isOwner,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace()
    ..myMember = member(isAdmin: isAdmin, isOwner: isOwner);
  // The settings list grew (Help + Linked accounts, 0051): a taller view
  // keeps the admin entries built in the lazy list.
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the calendar: it shows the person's own days and, beside them, the
/// bookings of every place, whatever the role.
Future<void> expectCalendarOfAllPlaces(WidgetTester tester) async {
  await tester.tap(find.text('Calendar'));
  await tester.pumpAndSettle();
  for (final tab in ['My calendar', 'Places']) {
    expect(
      find.descendant(of: find.byType(AppTabBar), matching: find.text(tab)),
      findsOneWidget,
      reason: tab,
    );
  }
}

void main() {
  testWidgets('owner boots into the shell with editor and members access',
      (tester) async {
    await bootAs(tester, isAdmin: true, isOwner: true);

    expect(find.byType(ShellBottomBar), findsOneWidget);
    // The app boots on the Reserve hub; the editor icon sits on Plan.
    await switchToPlanTab(tester);
    expect(find.byIcon(Icons.design_services_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    expect(find.text('Members & plans'), findsOneWidget);
  });

  testWidgets('admin boots into the shell with member management and the '
      'editor', (tester) async {
    await bootAs(tester, isAdmin: true, isOwner: false);

    expect(find.byType(ShellBottomBar), findsOneWidget);
    // #2137 — the Administrator holds manageSites by default, and editing
    // the floor plan is that permission's (0363).
    await switchToPlanTab(tester);
    expect(find.byIcon(Icons.design_services_outlined), findsOneWidget);

    await expectCalendarOfAllPlaces(tester);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    // 0044: admins reach member management too (reservation limits,
    // badges); owner-only knobs gate inside the screen.
    expect(find.text('Members & plans'), findsOneWidget);
  });

  testWidgets('worker boots into the shell without the editor', (tester) async {
    await bootAs(tester, isAdmin: false, isOwner: false);

    expect(find.byType(ShellBottomBar), findsOneWidget);
    expect(find.byIcon(Icons.design_services_outlined), findsNothing);

    // The bookings of every place are NOT an admin affordance: the plan and
    // the Reserve hub's week grid already show every member the whole
    // community's occupancy, so gating them here would only hide one view of
    // information that was never private.
    await expectCalendarOfAllPlaces(tester);
  });
}
