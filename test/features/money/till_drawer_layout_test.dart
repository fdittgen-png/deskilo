// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The cash drawer page by the room it has. Invariant: the tills are cards in a
// grid -- three side by side from 1320 of room, two from 880, one below -- with
// the terminal console in a column beside them (above them in one column);
// "Add a till" is the one filled action of the page (in the bar, under the
// thumb on a phone); the day close, the journal and the TSE are worded in the
// bar of a large window and entries of one menu below it; a till's editor and
// its lay-out are entries of the card's menu. At every width, in the five
// languages and at 1.3 text, nothing overflows, no title is cut and every
// control is a named target of 48 dp.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_layout_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart';

final _en = AppLocalizationsEn();

const _settings = DrawerSettings(
  blindCount: false,
  byDenomination: false,
  paidOutLimitMinor: 0,
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The page with the front counter open, every door of the bar and the
/// right to lay out the tills.
Future<DemoTillDrawer> _open(
  WidgetTester tester,
  Size size, {
  Locale? locale,
  double? textScale,
  List<DrawerTill>? tills,
}) async {
  final drawer = DemoTillDrawer(tills: tills)
    ..rules = (() => _settings)
    ..canSeeFinances = () => true;
  if (tills == null) {
    await drawer.openSession(
      'ws-1',
      requestId: 'seed',
      tillId: 'demo-till-front',
      floatMinor: 10000,
    );
  }
  await pumpApp(
    tester,
    const TillDrawerScreen(
      workspaceId: 'ws-1',
      currency: 'EUR',
      canManage: true,
      canCloseDay: true,
      showTse: true,
      showJournal: true,
      showConsole: true,
    ),
    size: size,
    locale: locale,
    textScale: textScale,
    overrides: [
      tillDrawerPortProvider.overrideWithValue(drawer),
      drawerSettingsProvider.overrideWith((ref) => _settings),
      counterBookPortProvider.overrideWithValue(
        DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20),
      ),
      purchasesProvider.overrideWith((ref, id) async => const []),
      mayLayOutTillsProvider.overrideWithValue(true),
    ],
  );
  await _settle(tester);
  return drawer;
}

Rect _rect(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

void main() {
  // the guards measure labels and titles: in the app's font, not the test's squares
  setUpAll(loadRealFonts);

  testWidgets('with room for three, the tills stand side by side and the '
      'console in a column beside them', (tester) async {
    await _open(tester, const Size(1440, 900));
    final front = _rect(tester, 'drawer-till-demo-till-front');
    final market = _rect(tester, 'drawer-till-demo-till-market');
    final bakery = _rect(tester, 'drawer-till-demo-till-bakery');
    final console = _rect(tester, 'terminal-console');
    expect(front.top, market.top);
    expect(market.top, bakery.top);
    expect(front.right, lessThan(market.left));
    expect(market.right, lessThan(bakery.left));
    expect(bakery.right, lessThan(console.left));
    expect(front.width, closeTo(market.width, 0.5));
    // the cards of a row are as tall as the tallest: the open till's
    expect(market.height, closeTo(front.height, 0.5));
    // the page uses the window, not a column in its middle
    expect(front.left, lessThan(40));
    expect(console.right, greaterThan(1400));
  });

  testWidgets('with room for two, the third till starts a second row', (
    tester,
  ) async {
    await _open(tester, const Size(1024, 768));
    final front = _rect(tester, 'drawer-till-demo-till-front');
    final market = _rect(tester, 'drawer-till-demo-till-market');
    final bakery = _rect(tester, 'drawer-till-demo-till-bakery');
    final console = _rect(tester, 'terminal-console');
    expect(front.top, market.top);
    expect(bakery.top, greaterThan(front.bottom));
    expect(bakery.left, front.left);
    expect(market.right, lessThan(console.left));
  });

  testWidgets('on a phone the cards are one column under the console, and '
      'Add a till is the bar under the thumb', (tester) async {
    await _open(tester, const Size(390, 844));
    final console = _rect(tester, 'terminal-console');
    final front = _rect(tester, 'drawer-till-demo-till-front');
    final market = _rect(tester, 'drawer-till-demo-till-market');
    expect(front.top, greaterThan(console.bottom - 0.5));
    expect(market.top, greaterThan(front.bottom));
    expect(front.left, market.left);
    expect(find.byType(FloatingActionButton), findsNothing);
    final add = _rect(tester, 'drawer-add-till');
    expect(add.top, greaterThan(700));
    expect(add.width, greaterThan(300));
    // one filled button on a phone: the card's next act is tonal there
    expect(visibleFilledButtons(), 1);
    await tester.tap(find.byKey(const ValueKey('drawer-add-till')));
    await _settle(tester);
    expect(find.text(_en.tillDrawerTillNewTitle), findsOneWidget);
  });

  testWidgets('the state is a chip, the expected cash the figure of an open '
      'till, and the next act the filled button of its card', (tester) async {
    await _open(tester, const Size(1440, 900));
    expect(find.text(_en.tillDrawerStateOpen('€100.00')), findsOneWidget);
    expect(find.text(_en.tillDrawerStateClosed), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('drawer-till-demo-till-front')),
        matching: find.text(_en.tillDrawerExpected('€100.00')),
      ),
      findsOneWidget,
    );
    final close = tester.widget<FilledButton>(
      find.byKey(const ValueKey('drawer-close-demo-till-front')),
    );
    expect(close.onPressed, isNotNull);
    expect(
      tester.widget(find.byKey(const ValueKey('drawer-entry-demo-till-front'))),
      isA<OutlinedButton>(),
    );
    expect(
      tester.widget(find.byKey(const ValueKey('drawer-open-demo-till-market'))),
      isA<FilledButton>(),
    );
  });

  testWidgets("a till's editor and lay-out are entries of its card's menu", (
    tester,
  ) async {
    await _open(tester, const Size(1440, 900));
    expect(
      find.byKey(const ValueKey('drawer-edit-demo-till-market')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey('drawer-menu-demo-till-market')),
    );
    await _settle(tester);
    expect(
      find.byKey(const ValueKey('drawer-layout-demo-till-market')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('drawer-edit-demo-till-market')),
    );
    await _settle(tester);
    expect(find.text(_en.tillDrawerEditTill), findsWidgets);
    expect(find.byKey(const ValueKey('drawer-till-save')), findsOneWidget);
  });

  testWidgets('the doors are worded in the bar of a large window, beside the '
      'filled Add a till', (tester) async {
    await _open(tester, const Size(1440, 900));
    for (final key in const [
      'drawer-day-close',
      'drawer-journal',
      'drawer-tse',
    ]) {
      expect(
        tester.widget(find.byKey(ValueKey(key))),
        isA<TextButton>(),
        reason: key,
      );
    }
    expect(find.byKey(const ValueKey('drawer-doors')), findsNothing);
    expect(
      tester.widget(find.byKey(const ValueKey('drawer-add-till'))),
      isA<FilledButton>(),
    );
    expect(_rect(tester, 'drawer-add-till').top, lessThan(60));
  });

  testWidgets('below a large window the doors are one menu, and each still '
      'opens', (tester) async {
    await _open(tester, const Size(1024, 768));
    expect(find.byKey(const ValueKey('drawer-tse')), findsNothing);
    expect(_rect(tester, 'drawer-add-till').top, lessThan(60));
    await tester.tap(find.byKey(const ValueKey('drawer-doors')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('drawer-day-close')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-journal')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-tse')), findsOneWidget);
  });

  testWidgets('with no till the empty state stands where the cards would, '
      'the console beside it', (tester) async {
    await _open(tester, const Size(1440, 900), tills: const []);
    final none = _rect(tester, 'drawer-no-tills');
    final console = _rect(tester, 'terminal-console');
    expect(find.text(_en.tillDrawerNoTills), findsOneWidget);
    expect(none.center.dx, lessThan(console.left));
  });

  testWidgets('a window dragged narrow and wide again keeps the open sheet '
      'and what was typed in it', (tester) async {
    await _open(tester, const Size(1440, 900));
    await tester.tap(
      find.byKey(const ValueKey('drawer-open-demo-till-market')),
    );
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('drawer-float')), '75');
    tester.view.physicalSize = const Size(390, 844);
    await _settle(tester);
    expect(find.text('75'), findsOneWidget);
    tester.view.physicalSize = const Size(1440, 900);
    await _settle(tester);
    expect(find.text('75'), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-open-submit')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tab walks the bar, then the cards in reading order, then the '
      'console', (tester) async {
    await _open(tester, const Size(1440, 900));
    final order = <String>[];
    for (var i = 0; i < 24; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) continue;
      focused.visitAncestorElements((e) {
        final key = e.widget.key;
        if (key is ValueKey<String> && key.value.startsWith('drawer-')) {
          if (!order.contains(key.value)) order.add(key.value);
          return false;
        }
        return true;
      });
    }
    int at(String key) => order.indexOf(key);
    expect(at('drawer-day-close'), 0, reason: '$order');
    expect(at('drawer-add-till'), greaterThan(at('drawer-tse')));
    expect(
      at('drawer-close-demo-till-front'),
      greaterThan(at('drawer-add-till')),
      reason: '$order',
    );
    expect(
      at('drawer-entry-demo-till-front'),
      greaterThan(at('drawer-close-demo-till-front')),
    );
    expect(
      at('drawer-open-demo-till-market'),
      greaterThan(at('drawer-entry-demo-till-front')),
    );
    expect(
      at('drawer-open-demo-till-bakery'),
      greaterThan(at('drawer-open-demo-till-market')),
    );
  });

  for (final width in const [390.0, 768.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets('at ${width.toInt()} the page breaks no rule', (tester) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, Size(width, 900));
      final details = <String>[];
      expect(
        {
          ...guardProblems(tester, width: width),
          ...cutInformationProblems(details: details),
        },
        isEmpty,
        reason: details.join('\n'),
      );
      semantics.dispose();
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final width in const [390.0, 1440.0]) {
      testWidgets('in ${locale.languageCode} at ${width.toInt()} and 1.3 text '
          'the page breaks no rule', (tester) async {
        final semantics = tester.ensureSemantics();
        await _open(tester, Size(width, 900), locale: locale, textScale: 1.3);
        final details = <String>[];
        expect(
          {
            ...guardProblems(tester, width: width),
            ...cutInformationProblems(details: details),
          },
          isEmpty,
          reason: details.join('\n'),
        );
        semantics.dispose();
      });
    }
  }
}
