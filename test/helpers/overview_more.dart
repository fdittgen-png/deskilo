// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the Overview below the first four, for a test that reads one of them.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens "More figures", where the page has it, and waits until its tiles are read.
Future<void> openMoreFigures(WidgetTester tester) async {
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  await settle();
  final more = find.byKey(const ValueKey('overview-more'));
  if (more.evaluate().isEmpty) return;
  await tester.ensureVisible(more);
  await tester.pump();
  // its title, not the middle: an open section is as tall as its tiles
  await tester.tapAt(tester.getTopLeft(more) + const Offset(24, 24));
  await settle();
}
