// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo shows the operator's page of how full a server is, with figures of its own, and takes a changed number after the
// second factor. A visitor creates a business there: the Demo's server has room.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/creation_room.dart';
import 'package:deskilo/features/workspace/providers/creation_room_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// Lets the app settle: the Demo has clocks that never stand still.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  testWidgets('the Demo shows what the jobs of its server did, one of them stuck', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await _settle(tester);
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go(Routes.installationDiagnostics);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('diagnostics-tab-jobs')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('instance-job-payment-reminders')), findsOneWidget);
    expect(find.byKey(const ValueKey('instance-job-session-notices')), findsOneWidget);
    expect(find.byKey(const ValueKey('instance-jobs-no-scheduler')), findsNothing);
  });

  testWidgets('the Demo shows how many businesses its server takes', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await _settle(tester);
    final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    app.read(routerProvider).go(Routes.installationDiagnostics);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('diagnostics-tab-businesses')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('instance-capacity-bar')), findsOneWidget);
    expect(find.textContaining('12'), findsWidgets);
    expect(find.text('ledger_entries'), findsOneWidget);
    expect(await app.read(creationRoomProvider.future), CreationRoom.open);
  });
}
