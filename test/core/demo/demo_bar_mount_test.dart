// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1379 — the Demo bar works where it is actually mounted.
//
// It renders from the app's own `builder`, which is ABOVE the Navigator.
// Everything up there is outside the Navigator's Overlay, so a tooltip,
// a popup menu, a dialog or a route push from the bar has nowhere to go:
// the first attempt shipped a `PopupMenuButton` and it threw *No Overlay
// widget found* the moment the demo was entered, taking the layout down
// with it.
//
// The test therefore mounts the bar in exactly that position — in a
// `MaterialApp.builder`, wrapping the Navigator rather than sitting
// inside it — and fails on any framework exception, which is what that
// class of mistake produces. Mounting it inside `home` instead would
// give it an Overlay and prove nothing.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/motion/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

Widget _wrap(BuildContext context, Widget? child) =>
    DemoControls(child: child ?? const SizedBox());

void main() {
  // The bar names the demo's date; the app's localization delegates load
  // the date data in production, these tests mount the bar without them.
  setUpAll(() => initializeDateFormatting('en'));

  /// The bar exactly where the app puts it: in `MaterialApp.builder`,
  /// wrapping the Navigator rather than sitting inside it. Nothing else
  /// of the app is here, so no boot timer outlives the test — but the
  /// position, which is the whole point, is identical.
  Widget appShapedLikeTheRealOne() => const DemoWorkspace(
        child: MaterialApp(
          home: Scaffold(body: SizedBox()),
          builder: _wrap,
        ),
      );

  testWidgets('the bar is usable above the Navigator, where it is mounted',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: appShapedLikeTheRealOne(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.takeException(),
      isNull,
      reason: 'a control up here that needs an Overlay throws — the defect '
          'this test exists for',
    );
    expect(find.byKey(DemoControls.resetKey), findsOneWidget);
    expect(find.byKey(DemoControls.viewAsKey), findsOneWidget);
    expect(find.byKey(DemoControls.leaveKey), findsOneWidget);

    // #4832 -- the viewpoints unfold in the bar itself: no menu, no Overlay.
    expect(
      container.read(demoSessionControllerProvider).persona,
      DemoPersona.owner,
    );
    await tester.tap(find.byKey(DemoControls.viewAsKey));
    await tester.pump(); // the bar unfolds in place: one frame
    await tester.tap(find.byKey(DemoControls.viewAsOption(DemoPersona.member))); // #4832 the viewpoints unfold
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500)); // the switch, bounded
    expect(
      container.read(demoSessionControllerProvider).persona,
      DemoPersona.member,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4832 -- Reset asks once: no keeps the visit, yes puts it back', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: appShapedLikeTheRealOne()));
    await tester.pumpAndSettle();
    final before = container.read(demoSessionControllerProvider).generation;

    await tester.tap(find.byKey(DemoControls.resetKey));
    await tester.pump(); // the bar unfolds in place: one frame
    expect(find.text('Put the demo back as it started? What you did here is lost.'), findsOneWidget);
    expect(container.read(demoSessionControllerProvider).generation, before, reason: 'asking resets nothing');
    await tester.tap(find.byKey(DemoControls.resetCancelKey));
    await tester.pump(); // the bar unfolds in place: one frame
    expect(container.read(demoSessionControllerProvider).generation, before);
    expect(find.byKey(DemoControls.resetConfirmKey), findsNothing);

    await tester.tap(find.byKey(DemoControls.resetKey));
    await tester.pump(); // the bar unfolds in place: one frame
    await tester.tap(find.byKey(DemoControls.resetConfirmKey));
    await tester.pumpAndSettle();
    expect(container.read(demoSessionControllerProvider).generation, greaterThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4832 -- the viewpoints are a choice: all four, the current one marked', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: appShapedLikeTheRealOne()));
    await tester.pumpAndSettle();
    expect(find.text('View as: The owner'), findsOneWidget);
    await tester.tap(find.byKey(DemoControls.viewAsKey));
    await tester.pump(); // the bar unfolds in place: one frame
    for (final p in DemoPersona.values) {
      final chip = tester.widget<ChoiceChip>(find.byKey(DemoControls.viewAsOption(p)));
      expect(chip.selected, p == DemoPersona.owner, reason: p.name);
    }
    await tester.tap(find.byKey(DemoControls.viewAsOption(DemoPersona.admin)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500)); // the switch, bounded
    expect(container.read(demoSessionControllerProvider).persona, DemoPersona.admin, reason: 'straight there, no stop on the way');
    expect(find.byKey(DemoControls.viewAsOption(DemoPersona.kiosk)), findsNothing, reason: 'the choice folds away');
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4832 -- on a phone the bar is one row', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: appShapedLikeTheRealOne()));
    await tester.pumpAndSettle();
    final row = tester.getCenter(find.byKey(DemoControls.viewAsKey)).dy;
    expect(tester.getCenter(find.byKey(DemoControls.resetKey)).dy, row);
    expect(tester.getCenter(find.byKey(DemoControls.leaveKey)).dy, row);
    expect(tester.getCenter(find.byKey(const ValueKey('demo-bar-date'))).dy, row);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a message of the previous persona goes with the switch',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: appShapedLikeTheRealOne(),
      ),
    );
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold))).showSnackBar(
      const SnackBar(content: Text('Booked')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Booked'), findsOneWidget);

    await tester.tap(find.byKey(DemoControls.viewAsKey));
    await tester.pump(); // the bar unfolds in place: one frame
    await tester.tap(find.byKey(DemoControls.viewAsOption(DemoPersona.member))); // #4832 the viewpoints unfold
    await tester.pumpAndSettle();
    expect(find.text('Booked'), findsNothing);
  });

  testWidgets('the bar honours reduced motion, because it has no motion to '
      'reduce', (tester) async {
    // #1381 — the Demo surfaces are the bar and the entry sheet. Neither
    // animates, so the check is that turning motion off changes nothing
    // and breaks nothing: a Demo-specific surface that only worked with
    // animations on would be a surface nobody with the accessibility
    // setting could use.
    final container = ProviderContainer();
    addTearDown(container.dispose);

    Future<String> barText({required bool animations}) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MotionSettings(
            animationsEnabled: animations,
            child: const DemoWorkspace(
              child: MaterialApp(
                home: DemoControls(child: Scaffold(body: SizedBox())),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join('|');
    }

    final moving = await barText(animations: true);
    final still = await barText(animations: false);
    expect(still, moving);
    expect(still, contains('Demo'));
  });

  testWidgets('the bar fits a 360 dp screen without overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DemoWorkspace(
          child: MaterialApp(
            home: DemoControls(child: Scaffold(body: SizedBox())),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('#4832 -- the bar says its one day in the person\'s own format, whatever the business\'s', (tester) async {
    await initializeDateFormatting('de');
    final container = ProviderContainer(overrides: [
      personalFormatProvider.overrideWithValue(const AppFormat(locale: 'en_US', currencyCode: 'EUR')),
      appFormatProvider.overrideWithValue(const AppFormat(locale: 'de_DE', currencyCode: 'EUR')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: appShapedLikeTheRealOne()));
    await tester.pump(const Duration(milliseconds: 300));
    final date = tester.widget<Text>(find.byKey(const ValueKey('demo-bar-date'))).data!;
    expect(date, contains('May'), reason: 'the person\'s format');
    expect(date, isNot(contains('Mai')), reason: 'never the business\'s spelling of the same day');
  });

  testWidgets('#4832 -- on a wide window the reset notice is no wider than it needs to be', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: appShapedLikeTheRealOne()));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(DemoControls.resetKey));
    await tester.pump();
    await tester.tap(find.byKey(DemoControls.resetConfirmKey));
    await tester.pump();
    final snack = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.width, lessThan(1440));
  });
}
