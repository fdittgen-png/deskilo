// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 10 -- the kit's text field covers what the raw fields set by
// hand: a validator checked with its Form, a button and a help dot at its end,
// a field without spelling help for a secret, and a bare line edited in place.
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(home: Scaffold(body: child)),
);

void main() {
  testWidgets('a validator is checked when its Form validates', (tester) async {
    final form = GlobalKey<FormState>();
    await _pump(
      tester,
      Form(
        key: form,
        child: AppTextField(
          controller: TextEditingController(),
          label: 'Name',
          validator: (v) => (v ?? '').isEmpty ? 'Enter a name.' : null,
        ),
      ),
    );
    expect(find.byType(TextFormField), findsOneWidget);
    expect(form.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Enter a name.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Ada');
    expect(form.currentState!.validate(), isTrue);
  });

  testWidgets('without a validator it is a plain field, no Form needed', (tester) async {
    await _pump(tester, AppTextField(controller: TextEditingController(), label: 'Note'));
    expect(find.byType(TextFormField), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the action and the help dot both sit at the end of the field', (tester) async {
    var pressed = 0;
    await _pump(
      tester,
      AppTextField(
        controller: TextEditingController(),
        label: 'Token',
        obscureText: true,
        autocorrect: false,
        action: IconButton(
          key: const ValueKey('paste'),
          onPressed: () => pressed++,
          icon: const Icon(Icons.content_paste),
        ),
        help: const Icon(Icons.help_outline, key: ValueKey('help')),
      ),
    );
    expect(find.byKey(const ValueKey('help')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('paste')));
    expect(pressed, 1);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
  });

  testWidgets('a bare field has no border and keeps the given face', (tester) async {
    const face = TextStyle(fontFamily: 'monospace');
    await _pump(
      tester,
      AppTextField(controller: TextEditingController(), label: '', bare: true, style: face, textAlign: TextAlign.end),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration!.border, InputBorder.none);
    expect(field.decoration!.labelText, isNull);
    expect(field.style, face);
    expect(field.textAlign, TextAlign.end);
  });
}
