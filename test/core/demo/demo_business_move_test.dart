// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A visitor of the Demo opens the move from the settings of the business, finds the line of a made-up new server in the form, and
// agrees to it. The Demo never lets the business go.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/navigation/routes.dart';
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

/// Presses [key].
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await _settle(tester);
  await tester.tap(target);
  await _settle(tester);
}

void main() {
  testWidgets('the owner of the Demo agrees to a made-up new server', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await _settle(tester);
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go(Routes.businessMove);
    await _settle(tester);
    expect(find.byKey(const ValueKey('business-move-nothing')), findsOneWidget);
    await _tap(tester, 'business-move-enter');
    await _tap(tester, 'business-move-check');
    expect(find.byKey(const ValueKey('business-move-server')), findsOneWidget);
    await _tap(tester, 'business-move-agree');
    expect(find.byKey(const ValueKey('business-move-agreed')), findsOneWidget);
    expect(find.byKey(const ValueKey('business-move-release')), findsNothing);
  });
}
