// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4056 — at the desk, Agenda and Alerts are views of the desk's own choice:
// the phone's view bar is not drawn under it, so the page has one view
// control; the alerts' count stands on the desk's Alerts; the two choices
// are labelled for what they choose; the top bar names the page on every
// view. Whatever board a business has, the inbox button leads to the decision
// it counts, and the board comes back as it was.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/desk_breadcrumb.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/desk_calendar.dart';

final _desk = find.byKey(const ValueKey('desk-mode'));
final _phoneBar = find.byKey(const ValueKey('calendar-view-switch'));

/// Each kind of business, by what its calendar can show.
const _kinds = <String, Map<String, Object?>>{
  'books places': {'placeBooking': true, 'sessions': false},
  'books places and plans classes': {'placeBooking': true, 'sessions': true},
  'plans classes only': {'placeBooking': false, 'sessions': true},
  'does neither': {'placeBooking': false, 'sessions': false},
};

final _decision = find.byKey(
  const ValueKey('pending-decisions-section-event-accept-e1'),
);
final _bell = find.byKey(const ValueKey('shell-events-bell'));

/// The app in a business with [flags], one decision waiting, on
/// `/calendar[query]`.
Future<void> _pumpBusiness(
  WidgetTester tester,
  Map<String, Object?> flags, {
  Size size = const Size(1440, 900),
  String query = '',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: flags),
        events: FakeEventRepository()
          ..events.add(
            WorkspaceEvent(
              id: 'e1',
              workspaceId: 'ws-1',
              type: EventType.payment,
              action: EventAction.created,
              actorMemberId: 'member-2',
              subjectMemberId: 'member-2',
              payload: const {'amount_cents': 1000},
              status: EventStatus.pending,
              createdAt: kTestNow,
            ),
          ),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await goTo(tester, '/calendar$query');
}

void main() {
  for (final MapEntry(key: kind, value: flags) in _kinds.entries) {
    for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
      testWidgets('a business that $kind, ${size.width.toInt()} px: the inbox '
          'button opens the decision it counts', (tester) async {
        await _pumpBusiness(tester, flags, size: size);
        expect(_decision, findsNothing);
        await tester.tap(_bell);
        await tester.pumpAndSettle();
        expect(_decision, findsOneWidget);
        expect(locationOf(tester), '/calendar?view=alerts');
        expect(tester.takeException(), isNull);
      });
    }
  }

  const planner = '?board=sessions&day=2026-08-12&view=month';
  final alertsButton = find.byKey(const ValueKey('planner-alerts'));

  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('${size.width.toInt()} px: the planner counts the decision on '
        'Alerts, and comes back on the view that was open', (tester) async {
      await _pumpBusiness(tester, _kinds['plans classes only']!, size: size, query: planner);
      expect(
        find.descendant(of: alertsButton, matching: find.text('1')),
        findsOneWidget,
      );
      await tester.tap(_bell);
      await tester.pumpAndSettle();
      expect(_decision, findsOneWidget);
      // A view leaves the alerts, on the day the board was on.
      final month = find.text('Month');
      await tester.ensureVisible(month);
      await tester.tap(month);
      await tester.pumpAndSettle();
      expect(_decision, findsNothing);
      expect(locationOf(tester), '/calendar$planner');
      // The planner's own entry leads there too.
      await tester.ensureVisible(alertsButton);
      await tester.pumpAndSettle();
      await tester.tap(alertsButton);
      await tester.pumpAndSettle();
      expect(_decision, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with room for a button of its own, Alerts is chosen and let go: '
      'the board is back as it was', (tester) async {
    await _pumpBusiness(tester, _kinds['books places and plans classes']!, query: planner);
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(_decision, findsOneWidget);
    expect(find.byKey(const ValueKey('planner-prev')), findsNothing);
    await tester.tap(alertsButton);
    await tester.pumpAndSettle();
    expect(_decision, findsNothing);
    expect(locationOf(tester), '/calendar$planner');
  });

  testWidgets('the place calendar comes back on the month that was open', (tester) async {
    await _pumpBusiness(tester, _kinds['books places']!, query: '?view=month&day=2026-08-12');
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(_decision, findsOneWidget);
    await tester.tap(find.byIcon(Icons.calendar_view_week_outlined));
    await tester.pumpAndSettle();
    expect(_decision, findsNothing);
    expect(locationOf(tester), '/calendar?view=month&day=2026-08-12');
  });

  testWidgets('the board of one business is not what another comes back to', (tester) async {
    await _pumpBusiness(tester, _kinds['books places and plans classes']!, query: planner);
    final container = ProviderScope.containerOf(tester.element(_bell));
    final workspaces = (container.read(workspaceRepositoryProvider) as FakeWorkspaceRepository).workspaces;
    workspaces.add(workspaces.first.copyWith(id: 'ws-2', name: 'Second'));
    container.invalidate(myWorkspacesProvider);
    container.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
    await tester.pumpAndSettle();
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-alerts-view')), findsOneWidget);
    expect(alertsButton, findsNothing, reason: 'the first board of the business, not the planner');
  });

  testWidgets('a saved link to the alerts of the planner opens them', (tester) async {
    await _pumpBusiness(tester, _kinds['books places and plans classes']!, query: '?board=sessions&view=alerts');
    expect(_decision, findsOneWidget);
    expect(alertsButton, findsOneWidget);
  });

  testWidgets('a business without alerts is offered none', (tester) async {
    await _pumpBusiness(
      tester,
      {..._kinds['plans classes only']!, 'eventsTab': false},
      query: '?view=alerts',
    );
    expect(alertsButton, findsNothing);
    expect(find.byKey(const ValueKey('planner-prev')), findsOneWidget);
  });

  testWidgets('a phone calendar without views opens the alerts and leads back', (tester) async {
    await _pumpBusiness(
      tester,
      {..._kinds['books places']!, 'calendarViews': false},
      size: const Size(390, 844),
    );
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(_decision, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-alerts-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-alerts-view')), findsNothing);
  });

  for (final query in ['?mode=agenda', '?view=alerts', '?mode=alerts']) {
    testWidgets('$query: one view control, the desk\'s', (tester) async {
      await pumpDeskCalendar(tester, query: query);
      expect(_desk, findsOneWidget);
      expect(_phoneBar, findsNothing, reason: 'no second selector');
      expect(
        find.descendant(
          of: find.byType(DeskBreadcrumb),
          matching: find.text('Calendar'),
        ),
        findsOneWidget,
        reason: 'the top bar names the page',
      );
    });
  }

  testWidgets('Alerts is the desk\'s own view, its count on it', (
    tester,
  ) async {
    await pumpDeskCalendar(tester, query: '?mode=agenda');
    final alerts = find.descendant(of: _desk, matching: find.text('Alerts'));
    expect(alerts, findsOneWidget);
    expect(
      find.descendant(
        of: _desk,
        matching: find.byWidgetPredicate(
          (w) =>
              w.key == const ValueKey('calendar-alerts-count') ||
              w.key == const ValueKey('calendar-alerts-unknown'),
        ),
      ),
      findsOneWidget,
      reason: 'how many are new, on the desk\'s choice',
    );
    await tester.tap(alerts);
    await tester.pumpAndSettle();
    expect(locationOf(tester), contains('mode=alerts'));
    expect(find.byKey(const ValueKey('calendar-alerts-view')), findsOneWidget);
    expect(_phoneBar, findsNothing);
  });

  testWidgets('the two choices say what they choose', (tester) async {
    await pumpDeskCalendar(tester, query: '?view=week');
    expect(find.text('Range'), findsOneWidget);
    expect(find.text('View'), findsOneWidget);
  });
}
