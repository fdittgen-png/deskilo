// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4794 -- the problem of a field that is not a text field (a group of chips, a span of hours) stands under it as a text
// field's error does: in the error colour, said when it appears, and nothing at all while there is none.
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Widget problem, {FieldErrors errors = const {}}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: FormErrorsScope(errors: errors, onEdit: (_) {}, child: problem),
    ),
  ),
);

void main() {
  testWidgets('a problem given is shown in the error colour and said when it appears', (tester) async {
    await _pump(tester, const FieldProblem(text: 'Choose a day.'));
    final text = tester.widget<Text>(find.text('Choose a day.'));
    final context = tester.element(find.text('Choose a day.'));
    expect(text.style?.color, Theme.of(context).colorScheme.error);
    final live = find.ancestor(
      of: find.text('Choose a day.'),
      matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)),
    );
    expect(live, findsOneWidget);
  });

  testWidgets('the form\'s problem under the field\'s key is shown; none draws nothing', (tester) async {
    await _pump(tester, const FieldProblem(fieldKey: 'service'), errors: const {'service': 'Choose a class.'});
    expect(find.text('Choose a class.'), findsOneWidget);

    await _pump(tester, const FieldProblem(fieldKey: 'service'), errors: const {'room': 'Choose a room.'});
    expect(find.byType(Text), findsNothing);
  });
}
