// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking page of the studio in a short window: the courses, the days, the filters and the classes fit, or scroll,
// without anything drawn over the edge.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/demo_studio.dart';

void main() {
  for (final size in const [Size(800, 600), Size(800, 480), Size(1366, 600), Size(390, 600)]) {
    testWidgets('at ${size.width.toInt()} by ${size.height.toInt()} the classes are reached and nothing overflows', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final outer = await enterDemoStudio(tester);
      await pumpDemoStudio(tester, outer, location: Routes.sessionBooking);
      expect(tester.takeException(), isNull);

      final act = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('session-book-'),
      );
      await tester.dragUntilVisible(act.first, find.byType(Scaffold).last, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(act.hitTestable(), findsWidgets, reason: 'a class can be booked');
      expect(tester.takeException(), isNull);
    });
  }
}
