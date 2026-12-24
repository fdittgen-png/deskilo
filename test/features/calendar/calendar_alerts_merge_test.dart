// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the calendar is where alerts and events live. With the calendar
// hub on there is no Alerts destination; the Calendar carries the pending
// count. What its Alerts tab holds, and who opens it, is proven with the
// calendar's page.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';

WorkspaceEvent _pending(String id) => WorkspaceEvent(
  id: id,
  workspaceId: 'ws-1',
  type: EventType.reservation,
  action: EventAction.created,
  actorMemberId: 'member-2',
  subjectMemberId: 'member-1',
  payload: const {},
  status: EventStatus.pending,
  createdAt: kTestNow,
);

Future<void> _pump(WidgetTester tester, {Map<String, dynamic>? flags}) async {
  tester.view.physicalSize = const Size(800, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final events = FakeEventRepository()
    ..events.addAll([_pending('e1'), _pending('e2')]);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        events: events,
        workspace: flags == null
            ? null
            : FakeWorkspaceRepository.withWorkspace(featureFlags: flags),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no Alerts destination: the Calendar carries the count', (
    tester,
  ) async {
    await _pump(tester);
    final bar = find.byType(ShellBottomBar);
    expect(
      find.descendant(of: bar, matching: find.text('Alerts')),
      findsNothing,
    );
    expect(
      find.descendant(of: bar, matching: find.byIcon(Icons.forum_outlined)),
      findsNothing,
    );
    expect(find.descendant(of: bar, matching: find.text('2')), findsOneWidget);
  });

  testWidgets('without the calendar hub the inbox destination remains', (
    tester,
  ) async {
    await _pump(tester, flags: const {'calendarHub': false});
    expect(
      find.descendant(
        of: find.byType(ShellBottomBar),
        matching: find.byIcon(Icons.forum_outlined),
      ),
      findsOneWidget,
    );
  });
}
