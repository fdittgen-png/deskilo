// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar shows the projects button the app hands it only to a person
// who issues invoices where standalone invoicing is on, with the calendar's
// views switched off and on alike: the button gates itself, in one place.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/features/calendar/presentation/screens/calendar_hub_screen.dart';
import 'package:deskilo/features/calendar/providers/calendar_providers.dart';
import 'package:deskilo/features/projects/presentation/project_button.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'projects_fixture.dart';

Future<void> _hub(
  WidgetTester tester, {
  required bool views,
  required Set<WorkspacePermission> permissions,
}) async {
  await pumpApp(
    tester,
    const CalendarHubScreen(projectsFor: projectButtonFor),
    size: const Size(900, 1600),
    overrides: [
      ...standardTestOverrides(),
      calendarItemsProvider.overrideWith(
        (ref, query) async =>
            const CalendarPage(subjectMemberId: 'm-1', items: [], locked: {}),
      ),
      projectCommandProvider.overrideWithValue(FakeProjectDoor().call),
      myPermissionsProvider.overrideWithValue(permissions),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.calendarTab,
        WorkspaceFeature.standaloneInvoicing,
        if (views) WorkspaceFeature.calendarViews,
      }),
    ],
  );
  await settle(tester);
}

void main() {
  for (final views in [false, true]) {
    testWidgets('views ${views ? 'on' : 'off'}: no projects button without '
        'the right to issue invoices, one with it', (tester) async {
      await _hub(tester, views: views, permissions: const {});
      expect(find.byKey(const ValueKey('projects-button')), findsNothing);

      await _hub(
        tester,
        views: views,
        permissions: const {WorkspacePermission.issueInvoices},
      );
      expect(find.byKey(const ValueKey('projects-button')), findsOneWidget);
    });
  }
}
