// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4608 -- a window made narrow and wide again (a phone turned, a desk window dragged) keeps what was typed on the pages
// that changed their frame: a VAT rate's name keeps its text, and a switch its state, from 1440 to 390 and back (the supplier form's is in
// test/features/money/supplier_form_resize_test.dart). The stock reorder page, which the desk walk does not open, is
// walked with Tab here.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'desk_walk_kit.dart';
import 'experience_guards.dart' show keyboardProblems;

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

/// The text of the first field under [of].
String _text(WidgetTester tester, Finder of) =>
    tester.widget<EditableText>(find.descendant(of: of, matching: find.byType(EditableText)).first).controller.text;

void main() {
  testWidgets('VAT rates: a name typed at the desk is still there after a phone width and back', (tester) async {
    await openWalkPage(tester, '/vat', const Size(1440, 900));
    if (_key('vat-rate-0').evaluate().isEmpty) {
      await tester.tap(_key('vat-add-rate'));
      await tester.pumpAndSettle();
    }
    final field = find.descendant(of: _key('vat-rate-0'), matching: find.byType(EditableText)).first;
    await tester.enterText(field, 'Reduced 2026');
    await tester.pump();
    await _resize(tester, const Size(390, 844));
    expect(_text(tester, _key('vat-rate-0')), 'Reduced 2026');
    await _resize(tester, const Size(1440, 900));
    expect(_text(tester, _key('vat-rate-0')), 'Reduced 2026');
    expect(tester.takeException(), isNull);
  });

  testWidgets('availability: a switch turned on at the desk keeps its state after a phone width and back', (tester) async {
    await openWalkPage(tester, '/availability', const Size(1440, 900));
    // the first switch that is off and may be turned on (turning off may ask first)
    final index = [
      for (final (i, e) in find.byType(Switch).evaluate().indexed)
        if (e.widget case Switch(value: false, onChanged: _?)) i,
    ].first;
    Switch at() => tester.widget<Switch>(find.byType(Switch).at(index));
    await tester.tap(find.byType(Switch).at(index));
    await tester.pumpAndSettle();
    expect(at().value, isTrue, reason: 'the switch turned on');
    await _resize(tester, const Size(390, 844));
    expect(at().value, isTrue);
    await _resize(tester, const Size(1440, 900));
    expect(at().value, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stock reorder at 1440: Tab reaches every control once, nothing is out of the keyboard\'s reach',
      (tester) async {
    await openWalkPage(tester, '/stock/reorder', const Size(1440, 900));
    expect(await keyboardProblems(tester), isEmpty);
  });
}
