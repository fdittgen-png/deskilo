// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The nested surfaces from the keyboard: Tab goes through the fields and then the last action, Escape and Back take only
// the surface on top and ask before a draft is lost, and the focus goes back to the control that opened it. And the
// calendars of a lease open near the date a person looks for.
import 'package:deskilo/core/time/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'experience_guards.dart';
import 'nested_surface_kit.dart';
import 'role_walk_kit.dart';

/// Opens [control] as the keyboard does: the focus on it, then Enter. Returns the control.
Future<Finder> _enter(RoleApp app, String control) async {
  final opener = await app.reach(control);
  app.stopOf(opener).requestFocus();
  await app.settle(3);
  await app.tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await app.settle();
  return opener;
}

/// Presses Escape, or the system's back when [back].
Future<void> _wayOut(RoleApp app, {required bool back}) async {
  back ? await app.tester.binding.handlePopRoute() : await app.tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await app.settle();
}

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // the site's form opens from a row of a table, which the arrow keys reach; the desk guards hold that
  for (final surface in [leaseForm, supplierForm, serviceForm]) {
    testWidgets('${surface.name}: Tab order, Escape, Back and the way back of the focus', (tester) async {
      final app = await RoleApp.start(tester, nestedWalker, const Size(1366, 768));
      await app.go(surface.page);
      for (final t in surface.taps.take(surface.taps.length - 1)) {
        await app.tap(t);
      }
      final under = app.window;
      final opener = await _enter(app, surface.taps.last);
      final open = app.window;
      expect(open, isNot(under), reason: 'Enter on the control opens it');

      await _wayOut(app, back: false);
      expect(app.window, under, reason: 'Escape closes an untouched form, and only it');
      expect(app.focusIn(opener), isTrue, reason: 'the focus is back on the control');

      await _enter(app, surface.taps.last);
      final fields = [for (final e in app.fields.evaluate()) (e.widget as EditableText).focusNode];
      final last = app.stopOf(await app.reach(surface.last));
      fields.first.requestFocus();
      await app.settle(3);
      final met = <FocusNode>[];
      // as many steps as a long form has stops; the round ends where it began
      for (var i = 0; i < 80 && !met.contains(FocusManager.instance.primaryFocus); i++) {
        met.add(FocusManager.instance.primaryFocus!);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect([for (final n in met) if (fields.contains(n) || n == last) n], [...fields, last]);

      await tester.enterText(app.fields.first, 'Half typed');
      await app.settle(3);
      for (final back in [false, true]) {
        await _wayOut(app, back: back);
        expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsOneWidget, reason: 'a draft is asked about');
        await app.tap('unsaved-changes-keep');
        expect(app.draft, 'Half typed');
      }
      if (surface.picker case final picker?) {
        for (final back in [false, true]) {
          final button = await _enter(app, picker);
          expect(find.byType(DatePickerDialog), findsOneWidget);
          await _wayOut(app, back: back);
          expect(find.byType(DatePickerDialog), findsNothing);
          expect(app.draft, 'Half typed', reason: 'only the calendar closed');
          expect(app.focusIn(button), isTrue, reason: 'the focus is back on the date');
        }
      }
      await _wayOut(app, back: false);
      await app.tap('unsaved-changes-discard');
      expect(app.window, under);
      expect(app.focusIn(opener), isTrue, reason: 'the focus is back after the draft was thrown away');
      await app.end();
    });
  }

  testWidgets('the calendars of a lease open near the date looked for', (tester) async {
    final app = await RoleApp.start(tester, nestedWalker, const Size(1366, 768));
    DateTime opensOn() => tester.widget<DatePickerDialog>(find.byType(DatePickerDialog)).initialDate!;
    final today = DateUtils.dateOnly(app.app.read(clockProvider).now());
    await app.openSurface(leaseForm);
    // the start is asked at the last step, which the flow's own test opens
    for (final control in ['lease-until']) {
      await app.tap(control);
      expect(opensOn().difference(today).inDays.abs(), lessThanOrEqualTo(1), reason: control);
      await app.leave('back');
    }
    await app.leave('back');
    await app.tap('lease-term-add-demo-lease-premises');
    await app.tap('term-from');
    expect(opensOn(), DateTime(today.year - 1, 7), reason: 'the start of the lease');
    await app.end();
  });
}
