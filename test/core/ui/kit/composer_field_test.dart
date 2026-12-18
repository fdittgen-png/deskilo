// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the kit's message composer: it grows from one line,
// Ctrl+Enter sends through the composer's own command, and the counter text
// the composer computes replaces the platform's.
import 'package:deskilo/core/ui/kit/composer_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('it grows from one line, and Ctrl+Enter sends', (tester) async {
    var sent = 0;
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppComposerField(
            controller: controller,
            label: 'Message',
            maxLength: 200,
            counter: '',
            onSend: () => sent++,
          ),
        ),
      ),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.minLines, 1);
    expect(field.maxLines, 5);
    expect(field.decoration!.counterText, '');

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(sent, 1);
  });

  testWidgets('without a send command it is the field alone', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppComposerField(controller: TextEditingController(), label: 'Reply', enabled: false),
        ),
      ),
    );
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });
}
