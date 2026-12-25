// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands behind a row of settings (settings_dialog.dart): a dialog in the middle over a page of a business, and in Me
// the panel everything opens in, with the same words, the same button and the same keys. In Me typed words are asked about
// before they are lost.
import 'package:deskilo/core/ui/me_kit/me_side_panel.dart';
import 'package:deskilo/core/ui/settings_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_kit/me_host.dart';

Widget _choice() => opener(
  'ask',
  (context) => showSettingsDialog<String>(
    context,
    builder: (dialog) => SettingsDialog.choice(
      title: 'Theme',
      about: const Text('For this device'),
      child: ListTile(title: const Text('Dark'), onTap: () => Navigator.of(dialog).pop('dark')),
    ),
  ),
);

Widget _fields(TextEditingController typed) => opener(
  'ask',
  (context) => showSettingsDialog<void>(
    context,
    builder: (dialog) => SettingsDialog.fields(
      title: 'Number',
      cancelKey: const ValueKey('cancel'),
      save: FilledButton(onPressed: () => Navigator.of(dialog).pop(), child: const Text('Save')),
      child: TextField(controller: typed),
    ),
  ),
);

Future<void> _ask(WidgetTester tester) async {
  await tester.tap(find.text('ask'));
  await tester.pumpAndSettle();
}

void main() {
  for (final inMe in const [true, false]) {
    testWidgets('a choice ${inMe ? 'opens in the panel in Me' : 'is a dialog over a business'}, taken with a tap', (
      tester,
    ) async {
      await pumpInMe(tester, _choice(), width: 1440, inMe: inMe);
      await _ask(tester);
      expect(find.byType(MeSidePanel), inMe ? findsOneWidget : findsNothing);
      expect(find.byType(SimpleDialog), inMe ? findsNothing : findsOneWidget);
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('For this device'), findsOneWidget);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(find.text('Dark'), findsNothing);
    });

    testWidgets('fields ${inMe ? 'in Me' : 'in a business'} are left by the same key', (tester) async {
      final typed = TextEditingController();
      addTearDown(typed.dispose);
      await pumpInMe(tester, _fields(typed), width: 1440, inMe: inMe);
      await _ask(tester);
      expect(find.text('Save'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cancel')));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsNothing);
    });
  }

  for (final width in const [390.0, 700.0]) {
    testWidgets('at ${width.round()}, where no panel has room beside the page, a setting of Me comes from below', (
      tester,
    ) async {
      await pumpInMe(tester, _choice(), width: width);
      await _ask(tester);
      expect(find.byKey(const ValueKey('task-sheet')), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('task-sheet')), findsNothing);
    });
  }

  testWidgets('in Me what was typed is asked about before it is lost', (tester) async {
    final typed = TextEditingController();
    addTearDown(typed.dispose);
    await pumpInMe(tester, _fields(typed), width: 1440);
    await _ask(tester);
    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('cancel')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Save'), findsOneWidget, reason: 'the fields stay until the question is answered');
  });
}
