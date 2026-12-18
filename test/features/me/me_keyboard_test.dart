// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- Me's keyboard (ME_DESIGN_LANGUAGE.md §7.5): G then a letter reaches each destination, Ctrl K opens the
// command bar, which finds an action or a day and does it, `?` lists Me's keys, a key typed into a field stays the
// field's, the device switch leaves only the Ctrl keys, and a place opened in the peek has an address: Esc lets go
// of it and gives the keyboard back to the place's card, the address brings the peek back, Back closes it. The
// item keys (E, S, X) are held where the items are: personal_overview_test and me_meeting_test.
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/shortcuts/bare_keys_switch.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/me/domain/me_typed_day.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _quai = PublicWorkspace('demo-quai', 'https://demo.invalid', 'key', {
  'name': 'Le Quai Numérique',
  'kinds': ['coworking'],
});

Finder get _view => _key('directory-view-${_quai.source}/${_quai.id}');

class _Keys implements BareKeysStore {
  _Keys({this.on = true});

  bool on;

  @override
  Future<bool> read() async => on;

  @override
  Future<void> write({required bool on}) async => this.on = on;
}

Future<GoRouter> _pump(WidgetTester tester, {_Keys? keys}) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    directory: FakeDirectoryRepository()..cards.add(_quai),
    size: const Size(1440, 900),
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      bareKeysStoreProvider.overrideWithValue(keys ?? _Keys()),
    ],
  );
  await goTo(tester, router, '/me');
  return router;
}

Future<void> _press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
  for (final k in keys) {
    await tester.sendKeyEvent(k);
  }
  await tester.pumpAndSettle();
}

Future<void> _ctrlK(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _question(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pumpAndSettle();
}

const _g = LogicalKeyboardKey.keyG;

void main() {
  setUpAll(initializeDateFormatting);

  testWidgets('G then a letter reaches each destination', (tester) async {
    final router = await _pump(tester);
    for (final (letter, path) in [
      (LogicalKeyboardKey.keyC, '/me/calendar'),
      (LogicalKeyboardKey.keyP, '/me/spaces'),
      (LogicalKeyboardKey.keyM, '/me/messages'),
      (LogicalKeyboardKey.keyD, '/me/discover'),
      (LogicalKeyboardKey.keyT, '/me'),
    ]) {
      await _press(tester, [_g, letter]);
      expect(router.state.uri.path, path, reason: 'G then ${letter.keyLabel}');
    }
  });

  testWidgets(
    'Ctrl K: a day typed opens the calendar on it; a destination by its name',
    (tester) async {
      final router = await _pump(tester);
      await _ctrlK(tester);
      expect(_key('me-command-bar'), findsOneWidget);
      await tester.enterText(_key('me-command-field'), '2026-12-15');
      await tester.pump();
      expect(_key('me-command-day'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(_key('me-command-bar'), findsNothing);
      expect(router.state.uri.toString(), '/me/calendar?day=2026-12-15');

      await _ctrlK(tester);
      await tester.enterText(_key('me-command-field'), 'Discover');
      await tester.pump();
      await tester.tap(_key('me-command-go-discover'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/me/discover');
    },
  );

  testWidgets('#5236 Ctrl K: a date that does not exist opens no other day and keeps the text', (tester) async {
    final router = await _pump(tester);
    final before = router.state.uri.toString();
    await _ctrlK(tester);
    await tester.enterText(_key('me-command-field'), '2026-02-31');
    await tester.pump();
    expect(_key('me-command-day'), findsNothing, reason: 'never the 3rd of March');
    expect(_key('me-command-day-impossible'), findsOneWidget);
    expect(find.textContaining('“2026-02-31” is not a day of the calendar'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(_key('me-command-day-impossible'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_key('me-command-bar'), findsOneWidget, reason: 'Enter and a tap leave the bar open');
    expect(find.text('2026-02-31'), findsOneWidget, reason: 'the text stays to be corrected');
    expect(router.state.uri.toString(), before);
  });

  testWidgets('#5236 an address naming a day that does not exist opens the calendar on no other day', (tester) async {
    final router = await _pump(tester);
    await goTo(tester, router, '/me/calendar?day=2026-02-31');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('March 3'), findsNothing);
    expect(find.textContaining('Mar 3'), findsNothing);
  });

  testWidgets('a key typed into the command bar is typing, never a shortcut', (
    tester,
  ) async {
    final router = await _pump(tester);
    await _ctrlK(tester);
    await _press(tester, [_g, LogicalKeyboardKey.keyC]);
    expect(_key('me-command-bar'), findsOneWidget);
    expect(router.state.uri.path, '/me');
  });

  testWidgets('? lists Me\'s keys', (tester) async {
    await _pump(tester);
    await _question(tester);
    expect(_key('shortcut-keys'), findsOneWidget);
    for (final id in [
      'search',
      'goToday',
      'goCalendar',
      'goDiscover',
      'nextItem',
      'doItem',
      'snoozeItem',
      'declineItem',
    ]) {
      expect(_key('shortcut-row-$id'), findsOneWidget, reason: id);
    }
  });

  testWidgets(
    'single-key shortcuts off: G then C does nothing, Ctrl K still opens the bar',
    (tester) async {
      final router = await _pump(tester, keys: _Keys(on: false));
      await _press(tester, [_g, LogicalKeyboardKey.keyC]);
      await _question(tester);
      expect(router.state.uri.path, '/me');
      expect(_key('shortcut-keys'), findsNothing);
      await _ctrlK(tester);
      expect(_key('me-command-bar'), findsOneWidget);
    },
  );

  testWidgets('the switch is kept on this device, in the Me functions', (
    tester,
  ) async {
    final keys = _Keys();
    final router = await _pump(tester, keys: keys);
    await goTo(tester, router, '/me/account');
    await tester.ensureVisible(_key('me-function-single-keys'));
    await tester.pumpAndSettle();
    await tester.tap(_key('me-function-single-keys'));
    await tester.pumpAndSettle();
    expect(keys.on, isFalse);
  });

  testWidgets(
    'a place in the peek has an address; Esc gives the keyboard back to its card',
    (tester) async {
      final router = await _pump(tester);
      await goTo(tester, router, '/me/discover');
      await tester.ensureVisible(_view);
      await tester.pumpAndSettle();
      // the place's View, as the keyboard reaches it
      FocusNode view() => Focus.of(
        tester.element(
          find.descendant(of: _view, matching: find.byType(Text)).first,
        ),
        createDependency: false,
      );
      view().requestFocus();
      await tester.pump();
      await _press(tester, [LogicalKeyboardKey.enter]);
      expect(_key('me-peek'), findsOneWidget);
      expect(
        router.state.uri.queryParameters['peek'],
        'place:https://demo.invalid/demo-quai',
      );

      await _press(tester, [LogicalKeyboardKey.escape]);
      expect(_key('me-peek'), findsNothing);
      expect(router.state.uri.queryParameters, isNot(contains('peek')));
      // its row may have been built anew while the peek was open: the View found again has the keyboard
      expect(
        view().hasPrimaryFocus,
        isTrue,
        reason: 'the keyboard is back on the place it opened',
      );

      // the address brings it back; the address without it (Back) closes it
      await goTo(
        tester,
        router,
        '/me/discover?peek=place:https://demo.invalid/demo-quai',
      );
      expect(_key('me-peek'), findsOneWidget);
      await goTo(tester, router, '/me/discover');
      expect(_key('me-peek'), findsNothing);
    },
  );

  test('a day is read as the person writes it, or as an ISO date', () {
    expect(MeTypedDay.address(DateTime(2026, 12, 5)), '2026-12-05');
    expect(
      MeTypedDay.read('2026-12-15', 'en', year: 2026),
      DateTime(2026, 12, 15),
    );
    expect(
      MeTypedDay.read('12/15/2026', 'en_US', year: 2026),
      DateTime(2026, 12, 15),
    );
    expect(
      MeTypedDay.read('15/12/2026', 'fr', year: 2026),
      DateTime(2026, 12, 15),
    );
    expect(MeTypedDay.read('15/12', 'fr', year: 2026), DateTime(2026, 12, 15));
    expect(MeTypedDay.read('Discover', 'en', year: 2026), isNull);
    expect(MeTypedDay.read('31/02/2026', 'fr', year: 2026), isNull);
  });

  group('#5236 a date that does not exist is never another day', () {
    MeDayReading? r(String t, String l, {int year = 2026}) => MeTypedDay.reading(t, l, year: year);
    test('ISO: impossible day or month, leap years', () {
      expect(r('2026-02-31', 'en'), isA<MeDayImpossible>());
      expect(r('2026-13-01', 'en'), isA<MeDayImpossible>());
      expect(r('2026-00-10', 'en'), isA<MeDayImpossible>());
      expect(r('2026-04-00', 'en'), isA<MeDayImpossible>());
      expect(r('2026-02-29', 'en'), isA<MeDayImpossible>());
      expect((r('2028-02-29', 'en')! as MeDayFound).day, DateTime(2028, 2, 29));
      expect(MeTypedDay.read('2026-02-31', 'en', year: 2026), isNull);
    });
    test('the person\'s own short date in en, fr and de', () {
      expect(r('2/30/2026', 'en_US'), isA<MeDayImpossible>());
      expect(r('31/02/2026', 'fr'), isA<MeDayImpossible>());
      expect(r('31.02.2026', 'de'), isA<MeDayImpossible>());
      expect((r('15.12.2026', 'de')! as MeDayFound).day, DateTime(2026, 12, 15));
      expect((r('15.12.', 'de')! as MeDayFound).day, DateTime(2026, 12, 15));
      expect((r('12/15', 'en_US')! as MeDayFound).day, DateTime(2026, 12, 15));
    });
    test('a year-less 29 February is read in the intended year', () {
      expect((r('29/02', 'fr', year: 2028)! as MeDayFound).day, DateTime(2028, 2, 29));
      expect(r('29/02', 'fr'), isA<MeDayImpossible>());
      expect(r('2/29', 'en_US'), isA<MeDayImpossible>());
    });
    test('a text that is no date stays a search', () {
      expect(r('Discover', 'en'), isNull);
      expect(r('Room 12', 'en'), isNull);
      expect(r('1-2', 'fr'), isNull, reason: 'not the French separator');
    });
    test('an address takes only an ISO day that exists', () {
      expect(MeTypedDay.ofAddress('2026-12-15'), DateTime(2026, 12, 15));
      expect(MeTypedDay.ofAddress('2026-02-31'), isNull);
      expect(MeTypedDay.ofAddress('15/12/2026'), isNull);
      expect(MeTypedDay.ofAddress(''), isNull);
    });
  });
}
