// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The browser takes the focus away when the element that had it goes; the app gives it back to what had it, so Esc still
// closes what is in front. A person who goes to another window is left there.
import 'dart:ui';

import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/core/ui/view_focus_keeper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page with a button of its own before the one that opens a panel, as the bar of the Demo stands before every page.
/// [inFirstFrame] is what the browser does as soon as the panel is first drawn.
Future<void> _pump(WidgetTester tester, {required bool leftToNothing, VoidCallback? inFirstFrame, Widget panel = const Text('panel')}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1440, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => ViewFocusKeeper(
        leftToNothing: () => leftToNothing,
        child: Column(
          children: [
            TextButton(onPressed: () {}, child: const Text('first', textDirection: TextDirection.ltr)),
            Expanded(child: child!),
          ],
        ),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTask<void>(context, size: TaskSize.standard, builder: (_) => panel),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  _tell(tester, ViewFocusState.focused);
  await tester.tap(find.text('open'));
  if (inFirstFrame != null) tester.binding.addPostFrameCallback((_) => inFirstFrame());
  await tester.pumpAndSettle();
  expect(find.byWidget(panel), findsOneWidget);
}

/// What the browser says of the window: it has the keyboard, or it has lost it.
void _tell(WidgetTester tester, ViewFocusState state) => tester.binding.platformDispatcher.onViewFocusChange!(
  ViewFocusEvent(viewId: tester.view.viewId, state: state, direction: ViewFocusDirection.forward),
);

Future<void> _esc(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Esc closes the panel after the browser took the focused element away', (tester) async {
    await _pump(tester, leftToNothing: true);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    _tell(tester, ViewFocusState.unfocused);
    await tester.pumpAndSettle();
    await _esc(tester);
    expect(find.text('panel'), findsNothing);
  });

  testWidgets('the window that gets the focus back gives it to the panel, not to its first button', (tester) async {
    await _pump(tester, leftToNothing: true);
    final before = FocusManager.instance.primaryFocus;
    _tell(tester, ViewFocusState.unfocused);
    _tell(tester, ViewFocusState.focused);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, before);
    await _esc(tester);
    expect(find.text('panel'), findsNothing);
  });

  testWidgets('Esc closes a panel whose first frame already took the pressed button away', (tester) async {
    await _pump(
      tester,
      leftToNothing: true,
      inFirstFrame: () {
        _tell(tester, ViewFocusState.unfocused);
        _tell(tester, ViewFocusState.focused);
      },
    );
    await _esc(tester);
    expect(find.text('panel'), findsNothing);
  });

  testWidgets('a person who puts the keyboard of the phone away does not get it back at once', (tester) async {
    await _pump(tester, leftToNothing: true, panel: const Material(child: TextField(autofocus: true)));
    expect(tester.testTextInput.isVisible, isTrue);
    _tell(tester, ViewFocusState.unfocused);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a field that takes the keyboard as its panel opens has it, whatever the browser took away', (tester) async {
    await _pump(
      tester,
      leftToNothing: true,
      panel: const Material(child: TextField(autofocus: true)),
      inFirstFrame: () {
        _tell(tester, ViewFocusState.unfocused);
        _tell(tester, ViewFocusState.focused);
      },
    );
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a press somewhere else takes the keyboard there, not back to what had it', (tester) async {
    await _pump(tester, leftToNothing: true);
    final before = FocusManager.instance.primaryFocus;
    final press = await tester.startGesture(tester.getCenter(find.text('panel')));
    _tell(tester, ViewFocusState.unfocused);
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, isNot(before));
    await press.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a person who went to another window keeps the keyboard there', (tester) async {
    await _pump(tester, leftToNothing: false);
    _tell(tester, ViewFocusState.unfocused);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, FocusManager.instance.rootScope);
    await _esc(tester);
    expect(find.text('panel'), findsOneWidget);
  });
}
