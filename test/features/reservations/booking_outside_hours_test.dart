// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A time outside the opening hours may be booked; the sheet says so, with what it costs, before the booking is made.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/plan_screen.dart' show pumpPlan, seatCenter;
import '../../helpers/screens/time_scroller.dart' show pickChipTime;

const _notice = ValueKey('booking-outside-hours');

void main() {
  testWidgets('a time in the evening is named as outside the opening hours, with what it costs', (tester) async {
    await pumpPlan(tester);
    await pickChipTime(tester, 'reserve-from-chip', hour: '20', minute: '00');
    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    expect(find.byKey(_notice), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(_notice), matching: find.textContaining('Outside the opening hours')),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byKey(_notice), matching: find.textContaining('costs')), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-confirm')), findsOneWidget);
  });

  testWidgets('a time within the opening hours says nothing', (tester) async {
    await pumpPlan(tester);
    await pickChipTime(tester, 'reserve-from-chip', hour: '13', minute: '00');
    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('booking-confirm')), findsOneWidget);
    expect(find.byKey(_notice), findsNothing);
  });
}
