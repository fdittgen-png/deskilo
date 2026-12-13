// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- a host's own keys: G then T completes on the very next key, a sequence beats a page's plain key, a bare
// key typed into a text field stays the field's, and a host whose bare keys are off answers only Ctrl/⌘ keys and lists
// only those. The keys overlay lists a host's own keys where that host is, and nowhere else.
import 'package:deskilo/core/shortcuts/app_shortcuts.dart';
import 'package:deskilo/core/shortcuts/shortcut_scope.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _navigator = GlobalKey<NavigatorState>();

const _host = {AppShortcutId.goToday, AppShortcutId.nextItem};

Future<List<AppShortcutId>> _pump(
  WidgetTester tester, {
  bool bareKeys = true,
  Set<AppShortcutId> page = const {AppShortcutId.today},
}) async {
  final fired = <AppShortcutId>[];
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: _navigator,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => ShortcutHost(
        enabled: true,
        bareKeys: bareKeys,
        dialogContext: () => _navigator.currentContext,
        onSearch: () => fired.add(AppShortcutId.search),
        handlers: {for (final id in _host) id: () => fired.add(id)},
        child: child!,
      ),
      home: ShortcutScope(
        handlers: {for (final id in page) id: () => fired.add(id)},
        child: const Scaffold(
          body: Focus(
            autofocus: true,
            child: Column(children: [TextField(key: ValueKey('field'))]),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return fired;
}

Future<void> _keys(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
  for (final k in keys) {
    await tester.sendKeyEvent(k);
  }
  await tester.pump();
}

void main() {
  testWidgets('G then T goes to Today; T alone is the page\'s key', (
    tester,
  ) async {
    final fired = await _pump(tester);
    await _keys(tester, [LogicalKeyboardKey.keyG, LogicalKeyboardKey.keyT]);
    expect(fired, [AppShortcutId.goToday]);
    fired.clear();
    await _keys(tester, [LogicalKeyboardKey.keyT]);
    expect(fired, [AppShortcutId.today]);
  });

  testWidgets('a sequence ends at the next key: G then J is J', (tester) async {
    final fired = await _pump(tester);
    await _keys(tester, [
      LogicalKeyboardKey.keyG,
      LogicalKeyboardKey.keyJ,
      LogicalKeyboardKey.keyT,
    ]);
    expect(fired, [AppShortcutId.nextItem, AppShortcutId.today]);
  });

  testWidgets('typed into a text field, G, T and J stay the field\'s', (
    tester,
  ) async {
    final fired = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('field')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('field')), '');
    await _keys(tester, [
      LogicalKeyboardKey.keyG,
      LogicalKeyboardKey.keyT,
      LogicalKeyboardKey.keyJ,
    ]);
    expect(fired, isEmpty);
  });

  testWidgets(
    'bare keys off: only Ctrl/⌘ keys answer, and only they are listed',
    (tester) async {
      final fired = await _pump(tester, bareKeys: false);
      await _keys(tester, [
        LogicalKeyboardKey.keyG,
        LogicalKeyboardKey.keyT,
        LogicalKeyboardKey.keyJ,
      ]);
      expect(fired, isEmpty);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(fired, [AppShortcutId.search]);
      final shown = ShortcutScope.shownAt(
        tester.element(find.byKey(const ValueKey('field'))),
      );
      expect(shown, [
        for (final id in shown)
          if (appShortcut(id).whileTyping) id,
      ]);
      expect(shown, contains(AppShortcutId.search));
    },
  );

  testWidgets(
    'the overlay lists the host\'s own keys where the host has them',
    (tester) async {
      await _pump(tester);
      final shown = ShortcutScope.shownAt(
        tester.element(find.byKey(const ValueKey('field'))),
      );
      expect(shown, containsAll(_host));
      expect(shown, isNot(contains(AppShortcutId.goCalendar)));
    },
  );

  test('a sequence is written as its two keys', () {
    expect(
      appShortcut(AppShortcutId.goCalendar).chords.first
          .label(TargetPlatform.linux),
      'G C',
    );
  });

  test('every Me key is a Me key, and the Me keys are §7.5\'s', () {
    final me = [
      for (final s in appShortcuts)
        if (s.reach == ShortcutReach.me) s.id,
    ];
    expect(me, [
      AppShortcutId.goToday,
      AppShortcutId.goCalendar,
      AppShortcutId.goPlaces,
      AppShortcutId.goMessages,
      AppShortcutId.goDiscover,
      AppShortcutId.nextItem,
      AppShortcutId.previousItem,
      AppShortcutId.doItem,
      AppShortcutId.snoozeItem,
      AppShortcutId.declineItem,
    ]);
  });
}
