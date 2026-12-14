// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the control that opens a choice menu: its face opens the lines,
// a chosen line answers its value, a greyed line answers nothing, and a
// disabled control opens nothing.
import 'package:deskilo/core/ui/kit/choice_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

List<MenuChoice<String>> _lines() => const [
  MenuChoice(key: ValueKey('line-heading'), label: 'Heading', enabled: false),
  MenuChoice(key: ValueKey('line-a'), label: 'A', value: 'a', checked: true),
  MenuChoice(key: ValueKey('line-b'), label: 'B', value: 'b'),
];

void main() {
  testWidgets('its face opens the lines and a chosen line answers its value', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? chosen;
    await tester.pumpWidget(
      _host(
        ChoiceMenuButton<String>(
          key: const ValueKey('menu'),
          tooltip: 'Pick',
          choices: _lines,
          onSelected: (v) => chosen = v,
          child: const Text('Face'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('line-b')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('line-heading')));
    await tester.pumpAndSettle();
    expect(chosen, isNull, reason: 'a greyed line answers nothing');
    await tester.tap(find.byKey(const ValueKey('line-b')));
    await tester.pumpAndSettle();
    expect(chosen, 'b');
    expect(find.byKey(const ValueKey('line-b')), findsNothing);
  });

  testWidgets('on a phone the same lines open as a sheet', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? chosen;
    await tester.pumpWidget(
      _host(
        ChoiceMenuButton<String>(
          key: const ValueKey('menu'),
          choices: _lines,
          onSelected: (v) => chosen = v,
        ),
      ),
    );
    expect(find.byType(IconButton), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListTile>(find.byKey(const ValueKey('line-heading'))).enabled,
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('line-a')));
    await tester.pumpAndSettle();
    expect(chosen, 'a');
  });

  testWidgets('a disabled control opens nothing', (tester) async {
    await tester.pumpWidget(
      _host(
        ChoiceMenuButton<String>(
          key: const ValueKey('menu'),
          enabled: false,
          choices: _lines,
          onSelected: (_) => fail('nothing to choose'),
          child: const Text('Face'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('line-a')), findsNothing);
  });
}
