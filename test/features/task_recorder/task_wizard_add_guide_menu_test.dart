// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 7 -- "Add a guide" is a short choice: at the desk a menu under
// the button (no sheet), on a phone the sheet. Each line says what it does.
import 'package:deskilo/features/task_recorder/presentation/screens/task_wizard/task_wizard_add_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// The button, and how many times the file path was taken.
Future<List<int>> _pumpButton(WidgetTester tester, Size size) async {
  final files = <int>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Consumer(
            builder: (context, ref, _) => Builder(
              builder: (button) => FilledButton(
                key: const ValueKey('task-wizard-add-guide'),
                onPressed: () => addGuide(
                  context,
                  ref,
                  fromFile: () async => files.add(1),
                  anchor: button,
                ),
                child: const Text('Add a guide'),
              ),
            ),
          ),
        ),
      ),
    ),
    size: size,
  );
  return files;
}

final _menuLines = find.byWidgetPredicate((w) => w is MenuItemButton);

void main() {
  testWidgets('at 1440 the two ways open as a menu under the button; no '
      'sheet', (tester) async {
    final files = await _pumpButton(tester, const Size(1440, 900));
    final button = find.byKey(const ValueKey('task-wizard-add-guide'));
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(_menuLines, findsNWidgets(2));
    final recording = find.byKey(const ValueKey('task-wizard-add-from-recording'));
    expect(tester.getRect(recording).top, greaterThanOrEqualTo(tester.getRect(button).bottom - 1));
    await tester.tap(find.byKey(const ValueKey('task-wizard-add-from-file')));
    await tester.pumpAndSettle();
    expect(_menuLines, findsNothing);
    expect(files, [1]);
  });

  testWidgets('at 390 the two ways open as the sheet', (tester) async {
    final files = await _pumpButton(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('task-wizard-add-guide')));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(_menuLines, findsNothing);
    expect(find.byKey(const ValueKey('task-wizard-add-from-recording')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('task-wizard-add-from-file')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(files, [1]);
  });
}
