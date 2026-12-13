// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 7 -- the house switch is a short choice: at the desk a menu
// anchored under its control (no sheet, no scrim, Escape closes it and the
// focus returns to the control), on a phone the sheet. The same lines, with
// the same keys, either way.
import 'package:deskilo/app/shell/house_switch.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

Workspace _space(String id, String name, String country, String currency) =>
    Workspace(
      id: id,
      name: name,
      countryCode: country,
      currencyCode: currency,
      timezone: 'Europe/Paris',
      inviteCode: 'X',
      environment: 'prod',
    );

final _head = _space('head', 'Atelier du Marché', 'FR', 'EUR');
final _zurich = _space('zh', 'Atelier Zürich', 'CH', 'CHF');
final _london = _space('ldn', 'Atelier London', 'GB', 'GBP');

/// A control that opens the houses of London, and what they answered.
Future<List<Workspace?>> _pumpControl(WidgetTester tester, Size size) async {
  final answers = <Workspace?>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('houses'),
              onPressed: () async => answers.add(
                await openHouses(
                  context,
                  current: _london,
                  houses: [_head, _zurich],
                ),
              ),
              child: const Text('Atelier London'),
            ),
          ),
        ),
      ),
    ),
    size: size,
  );
  return answers;
}

/// A scrim: a barrier that paints a colour over the page.
final _scrim = find.byWidgetPredicate(
  (w) => w is ModalBarrier && w.color != null && w.color!.a > 0,
);

void main() {
  testWidgets('at 1440 the houses open as a menu under the control: no sheet, '
      'no scrim, the current house checked, Escape closes it and the focus '
      'returns to the control', (tester) async {
    final answers = await _pumpControl(tester, const Size(1440, 900));
    final control = find.byKey(const ValueKey('houses'));
    // From the keyboard: Tab reaches the control, Enter opens the menu.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byKey(const ValueKey('house-sheet')), findsNothing);
    expect(_scrim, findsNothing);
    final lines = find.byWidgetPredicate((w) => w is MenuItemButton);
    // London (checked), the head, Zürich, then the way back to Me.
    expect(lines, findsNWidgets(4));
    final current = find.byKey(const ValueKey('house-ldn'));
    expect(
      find.descendant(of: current, matching: find.byIcon(Icons.check)),
      findsOneWidget,
    );
    expect(find.text('Atelier Zürich — Switzerland · CHF'), findsOneWidget);
    expect(find.byKey(const ValueKey('house-sheet-back-to-me')), findsOneWidget);
    // Anchored: the menu starts under the control, at its start edge.
    final under = tester.getRect(control);
    final first = tester.getRect(current);
    expect(first.top, greaterThanOrEqualTo(under.bottom - 1));
    expect((first.left - under.left).abs(), lessThan(24));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(lines, findsNothing);
    expect(answers, [null]);
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(
      focused?.findAncestorWidgetOfExactType<TextButton>()?.key ??
          focused?.widget.key,
      const ValueKey('houses'),
      reason: 'the focus is back on the control',
    );

    // A choice answers the house picked; the current one answers nothing.
    await tester.tap(control);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('house-zh')));
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
    await tester.tap(current);
    await tester.pumpAndSettle();
    expect(answers.map((w) => w?.id), [null, 'zh', null]);
  });

  testWidgets('at 390 the houses open as the sheet, with the same lines', (
    tester,
  ) async {
    final answers = await _pumpControl(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('houses')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byKey(const ValueKey('house-sheet')), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MenuItemButton), findsNothing);
    for (final id in ['ldn', 'head', 'zh']) {
      expect(find.byKey(ValueKey('house-$id')), findsOneWidget, reason: id);
    }
    expect(find.byKey(const ValueKey('house-sheet-back-to-me')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('house-head')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(answers.single?.id, 'head');
  });
}
