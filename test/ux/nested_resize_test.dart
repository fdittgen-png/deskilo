// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The nested surfaces while the window is dragged: one pixel before, at and after each edge the surface stands as that
// width asks, nothing overflows, its last action can be pressed, and the draft typed before the drag is still there.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'experience_guards.dart';
import 'nested_surface_kit.dart';
import 'role_walk_kit.dart';

/// One pixel either side of the first width of each class, and that width.
const _widths = [599.0, 600.0, 601.0, 839.0, 840.0, 841.0, 1199.0, 1200.0, 1201.0, 1599.0, 1600.0, 1601.0];

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final surface in nestedSurfaces) {
    testWidgets('${surface.name} keeps its form and its draft at every edge', (tester) async {
      final app = await RoleApp.start(tester, nestedWalker, const Size(599, 900));
      await app.openSurface(surface);
      // read once the page is there: opening it may derive records of its own
      final before = await app.stored(null);
      final typed = surface.form != SurfaceForm.sheet;
      if (typed) await tester.enterText(app.fields.first, 'Half typed');
      for (final width in [..._widths, ..._widths.reversed]) {
        await app.resize(Size(width, 900));
        app.expectForm(surface.form);
        await app.expectReachable(surface.last);
        if (typed) expect(app.draft, 'Half typed', reason: 'the draft at $width');
      }
      expect(await app.stored(null), before, reason: 'a resize submits nothing');
      await app.end();
    });
  }

  testWidgets('a day picked in the calendar over a draft survives every edge', (tester) async {
    final app = await RoleApp.start(tester, nestedWalker, const Size(599, 900));
    await app.openSurface(leaseForm);
    final before = await app.stored(null);
    await tester.enterText(app.fields.first, 'Half typed');
    await app.tap(leaseForm.picker!);
    final calendar = find.byType(DatePickerDialog);
    await tester.tap(find.descendant(of: calendar, matching: find.byTooltip('Next month')));
    await app.settle();
    await app.tap('text:15');
    DateTime? picked() => tester.widget<CalendarDatePicker>(find.byType(CalendarDatePicker)).initialDate;
    final day = picked();
    expect(day?.day, 15);
    for (final width in [..._widths, ..._widths.reversed]) {
      await app.resize(Size(width, 900));
      expect(calendar, findsOneWidget, reason: 'the calendar at $width');
      app.expectForm(SurfaceForm.dialog);
      await app.expectReachable('text:OK');
      expect(picked(), day, reason: 'the day at $width');
    }
    await app.tap('text:OK');
    expect(app.draft, 'Half typed');
    expect(await app.read(), contains('${day!.year}'));
    expect(await app.stored(null), before);
    await app.end();
  });
}
