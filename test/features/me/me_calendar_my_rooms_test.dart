// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A practitioner who reads no roster reaches their own rooms from the page they read their own week on; nobody else is
// offered them there.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

/// A week with nothing in it.
class _Empty implements MeCalendarRepository {
  const _Empty();

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      const MeCalendarPage([]);
}

/// The calendar of somebody who holds [permissions] in the business they work in.
Future<void> _pump(WidgetTester tester, Set<WorkspacePermission> permissions) async {
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      initialLocation: '/me/calendar',
      routes: [
        GoRoute(path: '/me/calendar', builder: (_, _) => MeCalendarScreen(openBusiness: (_, _, _) async {})),
        GoRoute(path: Routes.sessionMyRooms, builder: (_, _) => const Text('my rooms')),
      ],
    ),
    overrides: [
      meCalendarRepositoryProvider.overrideWithValue(const _Empty()),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  await tester.pumpAndSettle();
}

/// It stands behind the three dots of the calendar.
const _more = ValueKey('me-calendar-more');
const _entry = ValueKey('me-calendar-my-rooms');

void main() {
  testWidgets('a practitioner opens their rooms from their week', (tester) async {
    await _pump(tester, {WorkspacePermission.reserveRooms});
    await press(tester, find.byKey(_more));
    await press(tester, find.byKey(_entry));
    expect(find.text('my rooms'), findsOneWidget);
  });

  testWidgets('nobody else is offered them', (tester) async {
    await _pump(tester, {WorkspacePermission.viewRoster});
    await press(tester, find.byKey(_more));
    expect(find.byKey(const ValueKey('me-calendar-download')), findsOneWidget, reason: 'the menu is open');
    expect(find.byKey(_entry), findsNothing);
  });
}
