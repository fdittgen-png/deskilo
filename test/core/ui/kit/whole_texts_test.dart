// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shared parts of a form and of a list of tasks show their texts whole: a help text to its end, a chosen value in a
// field that is wide enough for it, a button with all its words, at the usual text size and at a larger one.
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/core/ui/kit/field_pair.dart';
import 'package:deskilo/core/ui/kit/todo_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pump_app.dart';
import '../../../helpers/whole_words.dart';
import '../../../ux/experience_guards.dart' show loadRealFonts;

const _help =
    'En France, la TVA des prestations de services est due à leur encaissement, ou à la facture si vous avez opté pour '
    'les débits. La TVA des biens que vous vendez est due à la livraison, quelle que soit votre option, et la facture '
    'le dit en toutes lettres. Ce choix vaut pour toutes les factures établies à partir de ce jour.';
const _value = "Services à l'encaissement, biens à la livraison";

/// [child] in a room [width] wide at the text size [scale].
Future<void> _pump(WidgetTester tester, double width, double scale, Widget child) => pumpApp(
  tester,
  Scaffold(
    body: SingleChildScrollView(
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: width, child: child),
      ),
    ),
  ),
  size: const Size(1440, 1000),
  textScale: scale,
);

void main() {
  setUpAll(loadRealFonts);

  for (final scale in const <double>[1, 1.3]) {
    testWidgets('a help text in a narrow field is read to its end at $scale', (tester) async {
      await _pump(
        tester,
        200,
        scale,
        Column(
          children: [
            AppTextField(label: 'A', helper: _help, controller: TextEditingController()),
            AppDropdownField<int>(label: 'B', helper: _help, value: 1, items: const [(1, 'x')], onChanged: (_) {}),
          ],
        ),
      );
      expect(cutTexts(tester, find.byType(Scaffold)), isEmpty);
    });

    for (final width in const <double>[358, 520, 760, 1000]) {
      testWidgets('two choices stand side by side only where their values are whole: $width px at $scale', (
        tester,
      ) async {
        Widget choice(String value) =>
            AppDropdownField<String>(label: 'Choix', value: value, items: [(value, value)], onChanged: (_) {});
        await _pump(
          tester,
          width,
          scale,
          FieldPair(values: const (_value, 'Chaque mois'), first: choice(_value), second: choice('Chaque mois')),
        );
        final first = tester.getTopLeft(find.byType(AppDropdownField<String>).first);
        final second = tester.getTopLeft(find.byType(AppDropdownField<String>).last);
        if (width == 1000) expect(second.dy, first.dy, reason: 'there is room for both');
        // on a phone with large text one line of the whole width is too short for the longest choice
        if (width > 400 || scale == 1) expect(cutTexts(tester, find.byType(FieldPair)), isEmpty);
        if (width < 600) expect(second.dy, greaterThan(first.dy));
      });
    }

    testWidgets('the button of a task keeps its words beside an open panel at $scale', (tester) async {
      for (final width in const <double>[320, 358, 480, 760]) {
        await _pump(
          tester,
          width,
          scale,
          TodoRow(
            icon: Icons.receipt_long_outlined,
            title: 'La TVA de janvier est à déclarer',
            caption: 'Une période',
            buttonLabel: 'Vérifier janvier 2027',
            buttonKey: const ValueKey('go'),
            onPressed: () {},
          ),
        );
        expect(tester.takeException(), isNull);
        expect(cutTexts(tester, find.byType(TodoRow)), isEmpty, reason: '$width px');
        expect(brokenWords(tester, find.byType(TodoRow)), isEmpty, reason: '$width px');
        expect(tester.getSize(find.byKey(const ValueKey('go'))).height, greaterThanOrEqualTo(44));
      }
    });
  }
}
