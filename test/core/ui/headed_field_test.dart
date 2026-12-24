// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A field under a column heading draws no label and still says it to a screen reader.
import 'package:deskilo/core/ui/app_text_field.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/core/ui/kit/headed_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Shows a text field and a choice, [headed] or on their own.
  Future<void> pump(WidgetTester tester, {required bool headed}) async {
    final text = TextEditingController(text: '2');
    addTearDown(text.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HeadedField(
          headed: headed,
          child: Column(children: [
            AppTextField(controller: text, label: 'Quantity'),
            AppDropdownField<String>(label: 'Unit', value: 'day', items: const [('day', 'Day')], onChanged: (_) {}),
          ]),
        ),
      ),
    ));
  }

  testWidgets('under a heading the label is heard and not drawn', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, headed: true);
    expect(find.text('Quantity'), findsNothing);
    expect(find.text('Unit'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Quantity')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Unit')), findsOneWidget);
    expect(tester.getSemantics(find.byType(TextField)), matchesSemantics(isTextField: true, label: 'Quantity', value: '2', hasEnabledState: true, isEnabled: true, isFocusable: true, hasTapAction: true, hasFocusAction: true));
    semantics.dispose();
  });

  testWidgets('without a heading the field draws its label', (tester) async {
    await pump(tester, headed: false);
    expect(find.text('Quantity'), findsOneWidget);
    expect(find.text('Unit'), findsOneWidget);
  });
}
