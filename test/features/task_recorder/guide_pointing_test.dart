// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the player points at when a name is on the page twice (R23), and how
// the list of steps tells "left out" from "still open" (R24).
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/presentation/ui_capture/ui_key_names.dart';
import 'package:deskilo_task_guide_ui/ui_tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/guide_player_app.dart';

/// Two controls of one name; [second] says where the other one is.
Widget _twice(Widget Function(Widget control) second) {
  Widget control(String text) => TextButton(
    key: const ValueKey(buttonKey),
    onPressed: () {},
    child: Text(text),
  );
  return Scaffold(
    body: Stack(
      children: [
        Align(alignment: Alignment.topLeft, child: control('seen')),
        second(control('other')),
      ],
    ),
  );
}

void main() {
  final guide = guideOf([
    performStep('g1', RecorderActions.uiTap, buttonKey),
    performStep('g2', RecorderActions.uiTap, fieldKey),
  ]);

  final hidden = <String, Widget Function(Widget)>{
    'left of the screen': (c) => Positioned(left: -500, top: 40, child: c),
    'without size': (c) => SizedBox.shrink(
      child: OverflowBox(maxWidth: 0, maxHeight: 0, child: c),
    ),
    'kept but not shown': (c) => Visibility(
      visible: false,
      maintainState: true,
      child: c,
    ),
  };
  for (final MapEntry(key: where, value: second) in hidden.entries) {
    testWidgets('R23 of two the visible one is meant: other $where', (
      tester,
    ) async {
      await tester.pumpWidget(MaterialApp(home: _twice(second)));
      final found = controlNamed(buttonKey, uiControlNames);
      expect(found, isNotNull);
      expect(
        find.descendant(
          of: find.byElementPredicate((e) => identical(e, found)),
          matching: find.text('seen'),
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('R23 with both visible the player says so', (tester) async {
    final container = await pumpPlayer(
      tester,
      form: _twice((c) => Positioned(left: 200, top: 200, child: c)),
    );
    container.read(guideSessionProvider.notifier).start(guide);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('guide-host-twice')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('guide-host-not-on-screen')),
      findsNothing,
    );
  });

  testWidgets('R24 "left out" and "still open" have their own icons', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final container = await pumpPlayer(tester);
    container.read(guideSessionProvider.notifier)
      ..start(guide)
      ..skip();
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const ValueKey('guide-host-steps')));
    await tester.pumpAndSettle();
    final icons = tester
        .widgetList<Icon>(
          find.descendant(
            of: find.byKey(const ValueKey('guide-host-step-list')),
            matching: find.byType(Icon),
          ),
        )
        .toList();
    expect(icons, hasLength(2));
    expect(icons.first.icon, isNot(icons.last.icon));
    for (final icon in icons) {
      expect(icon.semanticLabel, isNotEmpty);
    }
    handle.dispose();
  });
}
