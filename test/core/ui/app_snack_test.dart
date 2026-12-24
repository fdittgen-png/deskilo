// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #209: semantic snackbars. The three variants must float and carry their
// severity color (error = colorScheme.error, success = the #196 status
// token, info = theme default), and `replace: true` must keep the
// pre-#209 clearSnackBars semantics (newest message wins). A notice closes by
// itself, except a refusal that carries its way out: that one waits.
import 'package:deskilo/core/theme/status_colors.dart';
import 'package:deskilo/core/trace/refusal_action.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Pumps a minimal host whose button runs [show] with a live context.
Future<void> pumpHost(
  WidgetTester tester,
  void Function(BuildContext context) show, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('show'),
          ),
        ),
      ),
    ),
  );
}

Future<void> showAndSettle(WidgetTester tester) async {
  await tester.tap(find.text('show'));
  // Entry animation only — snackbars auto-dismiss later.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

SnackBar snackOf(WidgetTester tester) =>
    tester.widget<SnackBar>(find.byType(SnackBar));

Text contentTextOf(WidgetTester tester, String text) => tester.widget<Text>(
      find.descendant(of: find.byType(SnackBar), matching: find.text(text)),
    );

void main() {
  testWidgets('a notice after a wait is shown when the row that asked is gone', (tester) async {
    late BuildContext row;
    late BuildContext page;
    final there = ValueNotifier(true);
    addTearDown(there.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: there,
            builder: (context, shown, _) => !shown
                ? const SizedBox()
                : Builder(
                    builder: (context) {
                      row = context;
                      return const Text('row');
                    },
                  ),
          ),
        ),
      ),
    );
    page = AppSnack.pageOf(row);
    there.value = false;
    await tester.pump();
    expect(row.mounted, isFalse);
    expect(page.mounted, isTrue);
    AppSnack.success(page, 'done');
    await tester.pump();
    expect(find.text('done'), findsOneWidget);
  });

  for (final (size, width) in [(const Size(1440, 900), 400.0), (const Size(390, 800), null)]) {
    testWidgets('a narrow notice at ${size.width.round()} px is ${width ?? 'as wide as the window'}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpHost(tester, (context) => AppSnack.success(context, 'back', narrow: true));
      await showAndSettle(tester);
      expect(snackOf(tester).width, width);
    });
  }

  testWidgets('error: floating, error background, onError text',
      (tester) async {
    await pumpHost(tester, (context) => AppSnack.error(context, 'nope'));
    final scheme =
        Theme.of(tester.element(find.text('show'))).colorScheme;

    await showAndSettle(tester);

    final snack = snackOf(tester);
    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.backgroundColor, scheme.error);
    expect(contentTextOf(tester, 'nope').style?.color, scheme.onError);
  });

  testWidgets('success: floating, light-theme status token and on-color',
      (tester) async {
    await pumpHost(tester, (context) => AppSnack.success(context, 'saved'));

    await showAndSettle(tester);

    final snack = snackOf(tester);
    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.backgroundColor, AppStatusColors.success);
    expect(
      contentTextOf(tester, 'saved').style?.color,
      AppStatusColors.onSuccess,
    );
  });

  testWidgets('success: dark theme uses the dark tint and its on-color',
      (tester) async {
    await pumpHost(
      tester,
      (context) => AppSnack.success(context, 'saved'),
      brightness: Brightness.dark,
    );

    await showAndSettle(tester);

    expect(snackOf(tester).backgroundColor, AppStatusColors.successDark);
    expect(
      contentTextOf(tester, 'saved').style?.color,
      AppStatusColors.onSuccessDark,
    );
  });

  testWidgets('info: floating, theme-default look (no color override)',
      (tester) async {
    await pumpHost(tester, (context) => AppSnack.info(context, 'notice'));

    await showAndSettle(tester);

    final snack = snackOf(tester);
    expect(snack.behavior, SnackBarBehavior.floating);
    expect(snack.backgroundColor, isNull);
    expect(contentTextOf(tester, 'notice').style, isNull);
  });

  testWidgets('replace: true clears the queue — the newest message wins',
      (tester) async {
    await pumpHost(tester, (context) {
      AppSnack.info(context, 'first');
      AppSnack.info(context, 'second', replace: true);
    });

    await showAndSettle(tester);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });

  // #4849 -- a notice with an action stayed until the persona changed: a
  // SnackBar with an action persists by default, and never timed out with
  // assistive technology on. Every notice now closes by itself.
  for (final assisted in [false, true]) {
    testWidgets('#4849 a notice with an action closes by itself '
        '(screen reader ${assisted ? 'on' : 'off'})', (tester) async {
      if (assisted) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      await pumpHost(
        tester,
        (context) => AppSnack.success(context, 'Reserved P1',
            action: SnackBarAction(label: 'Details', onPressed: () {})),
      );
      await showAndSettle(tester);
      expect(find.text('Reserved P1'), findsOneWidget);
      // With a screen reader it stays long enough to reach the action, and
      // shows a close.
      expect(snackOf(tester).showCloseIcon, assisted);

      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.text('Reserved P1'), findsNothing);
    });
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('at ${width.round()} a notice with two buttons has them together ${width < 600 ? 'under' : 'beside'} '
        'the sentence', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const sentence = 'Saved to Documents/Invoices/2026-0012 Table Saint-Paul.pdf.';
      final pressed = <String>[];
      await pumpHost(
        tester,
        (context) => AppSnack.success(
          context,
          sentence,
          action: SnackBarAction(label: 'Open', onPressed: () => pressed.add('open')),
          secondaryAction: SnackBarAction(label: 'Show in folder', onPressed: () => pressed.add('folder')),
        ),
      );
      await showAndSettle(tester);
      expect(tester.takeException(), isNull);
      final said = tester.getRect(find.text(sentence));
      final folder = tester.getRect(find.widgetWithText(SnackBarAction, 'Show in folder'));
      final open = tester.getRect(find.widgetWithText(SnackBarAction, 'Open'));
      expect(open.center.dy, folder.center.dy);
      expect(open.left, greaterThanOrEqualTo(folder.right));
      expect(said.width, greaterThan(200));
      if (width < 600) {
        expect(folder.top, greaterThanOrEqualTo(said.bottom));
      } else {
        expect(folder.left, greaterThanOrEqualTo(said.right));
      }
      await tester.tap(find.text('Show in folder'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(pressed, ['folder']);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  group('a refusal with its way out', () {
    const sentence = 'The number of the business is missing.';

    /// Raises the refusal with a button that runs [run].
    void refuse(BuildContext context, {VoidCallback? run}) => AppSnack.error(
      context,
      sentence,
      wayOut: RefusalAction.run('Enter the number', run ?? () {}),
    );

    testWidgets('waits for the person; its close button has a name', (tester) async {
      await pumpHost(tester, refuse);
      await showAndSettle(tester);
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(find.text(sentence), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text(sentence), findsNothing);
    });

    testWidgets('following it closes it', (tester) async {
      var ran = 0;
      await pumpHost(tester, (context) => refuse(context, run: () => ran++));
      await showAndSettle(tester);
      await tester.tap(find.text('Enter the number'));
      await tester.pumpAndSettle();
      expect(ran, 1);
      expect(find.text(sentence), findsNothing);
    });

    testWidgets('gives way to the next notice, and the queue then works as before', (tester) async {
      late BuildContext host;
      await pumpHost(tester, (context) {
        host = context;
        refuse(context);
      });
      await showAndSettle(tester);
      AppSnack.info(host, 'second');
      AppSnack.info(host, 'third');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(sentence), findsNothing);
      expect(find.text('second'), findsOneWidget, reason: 'an ordinary notice is not replaced by the next one');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5)); // its time is over
      await tester.pumpAndSettle();
      expect(find.text('third'), findsOneWidget);
    });

    testWidgets('opens its page after the sheet that raised it is gone', (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (sheet) => TextButton(
                    onPressed: () {
                      AppSnack.error(sheet, sentence, wayOut: const RefusalAction.open('Open the page', '/number'));
                      Navigator.of(sheet).pop();
                    },
                    child: const Text('save'),
                  ),
                ),
                child: const Text('show'),
              ),
            ),
          ),
          GoRoute(path: '/number', builder: (_, _) => const Scaffold(body: Text('the number'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('show'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open the page'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('the number'), findsOneWidget);
      expect(find.text(sentence), findsNothing);
    });

    for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
      testWidgets('at ${width.round()}, text size $scale: the button is '
          '${width < 600 ? 'under' : 'beside'} the sentence', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpHost(tester, refuse);
        await showAndSettle(tester);
        expect(tester.takeException(), isNull);
        final said = tester.getRect(find.text(sentence));
        final button = tester.getRect(find.byType(SnackBarAction));
        final close = tester.getRect(find.byTooltip('Close'));
        if (width < 600) {
          expect(button.top, greaterThanOrEqualTo(said.bottom));
        } else {
          expect(button.left, greaterThanOrEqualTo(said.right));
          expect(button.top, lessThan(said.bottom));
        }
        expect(close.right, lessThanOrEqualTo(width));
        expect(button.left, greaterThanOrEqualTo(0));
      });
    }
  });
}
