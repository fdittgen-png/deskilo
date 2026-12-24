// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's menu in the peek, at 390 and 1440: each entry is reached and chosen with the keyboard alone, a screen reader
// hears which entry holds and which cannot be used, and closing the menu chooses nothing.
import 'package:deskilo/features/me/presentation/kit/me_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws one menu of three entries on a window of [size]; the values chosen are added to [picked].
Future<void> _pump(WidgetTester tester, Size size, List<int?> picked) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: MeMenuButton<int?>(
            key: const ValueKey('menu'),
            title: 'Sort',
            tooltip: 'Sort my places',
            onSelected: picked.add,
            entries: const [
              MeMenuEntry(key: ValueKey('owner'), value: 9, enabled: false, child: Text('Not for you')),
              MeMenuEntry(key: ValueKey('hand'), value: 1, checked: true, child: Text('By hand')),
              MeMenuEntry(key: ValueKey('none'), value: null, checked: false, child: Text('No order')),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Presses [key] and lets the peek come or go.
Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  for (final (size, width) in [(const Size(390, 800), '390'), (const Size(1440, 900), '1440')]) {
    testWidgets('at $width, the keyboard opens the menu, walks it and chooses', (tester) async {
      final picked = <int?>[];
      await _pump(tester, size, picked);
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(find.byKey(const ValueKey('me-menu')), findsOneWidget);
      // the first entry that can be used holds the focus
      await _press(tester, LogicalKeyboardKey.enter);
      expect(picked, [1]);
      expect(find.byKey(const ValueKey('me-menu')), findsNothing);

      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(picked, [1, null], reason: 'an entry without a value is a choice too');

      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.byKey(const ValueKey('me-menu')), findsNothing);
      expect(picked, hasLength(2));
    });
  }

  testWidgets('a screen reader hears the choice that holds and the entry that cannot be used', (tester) async {
    final semantics = tester.ensureSemantics();
    final picked = <int?>[];
    await _pump(tester, const Size(390, 800), picked);
    await tester.tap(find.byTooltip('Sort my places'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester.getSemantics(find.byKey(const ValueKey('hand'))),
      isSemantics(label: 'By hand', hasCheckedState: true, isChecked: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey('owner'))),
      isSemantics(label: 'Not for you', isEnabled: false),
    );
    expect(tester.getSize(find.byKey(const ValueKey('hand'))).height, greaterThanOrEqualTo(48));
    semantics.dispose();
  });
}
