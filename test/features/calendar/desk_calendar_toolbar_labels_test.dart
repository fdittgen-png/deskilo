// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4822 — the calendar toolbar never ends on a label: "View" and "Range"
// each stay on the line of the control they name, whatever the width.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/desk_calendar.dart';

void _expectOnOneLine(WidgetTester tester, Finder label, Key control) {
  final text = tester.getRect(label);
  final button = tester.getRect(find.byKey(control));
  // Same line: the label sits within the control's height, before it.
  expect(text.center.dy, inInclusiveRange(button.top, button.bottom));
  expect(text.right, lessThanOrEqualTo(button.left));
}

void main() {
  for (final size in const [Size(1432, 735), Size(1920, 1080)]) {
    testWidgets('at ${size.width.toInt()} px each toolbar label stays with '
        'its control', (tester) async {
      await pumpDeskCalendar(
        tester,
        size: size,
        query: '?view=week&day=${demoToday()}',
      );
      _expectOnOneLine(
        tester,
        find.text('View'),
        const ValueKey('desk-mode'),
      );
      _expectOnOneLine(
        tester,
        find.text('Range'),
        const ValueKey('desk-view'),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
