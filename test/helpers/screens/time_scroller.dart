// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in time_scroller_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/features/plan/presentation/widgets/floor_plan_painter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Taps the header time chip [chipKey] ('reserve-from-chip'/'reserve-to-chip'),
/// switches the Material time picker to keyboard input mode (the reliable
/// widget-test path — dragging the clock dial is not) and enters the time.
/// [hour] is 24-hour. Since #5002 the dialog follows the person's clock (their choice, else the business's
/// convention): on a 12-hour dial the helper converts and taps the meridiem button, on a 24-hour one it types
/// the hour as given.
Future<void> pickChipTime(
  WidgetTester tester,
  String chipKey, {
  required String hour,
  required String minute,
}) async {
  await tester.tap(find.byKey(ValueKey(chipKey)));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await tester.pumpAndSettle();
  final h24 = int.parse(hour);
  final isPm = h24 >= 12;
  final meridiem = find.text(isPm ? 'PM' : 'AM');
  final twelveHour = meridiem.evaluate().isNotEmpty;
  var h12 = h24 % 12;
  if (h12 == 0) h12 = 12;
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.first, twelveHour ? '$h12' : '$h24');
  await tester.enterText(fields.last, minute);
  if (twelveHour) {
    await tester.tap(meridiem);
    await tester.pump();
  }
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

/// The painter of the live plan canvas.
FloorPlanPainter planPainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byKey(const ValueKey('reserve-plan-canvas')),
  );
  return paint.painter! as FloorPlanPainter;
}
