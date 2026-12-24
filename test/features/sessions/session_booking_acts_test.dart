// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one act of a class on Classes, for whoever does not see the page or uses no mouse: each button says its class, its day
// and its time, so that no two sound alike, and the keyboard stays on the class once its button changed.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/session_booking.dart';

/// What a screen reader says of the acts within [page]: the list, or the details that lie over it.
List<String> _acts(WidgetTester tester, String page) => [
  for (final button
      in find
          .descendant(
            of: find.byKey(ValueKey(page)),
            matching: find.byWidgetPredicate((w) => w is ButtonStyleButton && '${w.key}'.contains('session-')),
          )
          .evaluate())
    tester.getSemantics(find.byWidget(button.widget)).label,
];

void main() {
  for (final (size, query) in const [(Size(1440, 900), ''), (Size(390, 1600), '?session=demo-session-yoga-3')]) {
    testWidgets('at ${size.width.toInt()} each act names its class to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpClassesToBook(tester, size: size, query: query);
      final labels = _acts(tester, query.isEmpty ? 'session-booking' : 'class-offer');
      expect(labels, hasLength(greaterThan(5)));
      expect(labels.toSet(), hasLength(labels.length), reason: 'no two acts say the same: $labels');
      expect(
        labels.where((label) => !RegExp(r'^[^:]+: [^,]+, .+, .+').hasMatch(label)),
        isEmpty,
        reason: 'each says its word, then the class, its day and its time: $labels',
      );
      expect(find.text('Book'), findsWidgets, reason: 'the button keeps its short word');
      semantics.dispose();
    });
  }

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()} a class booked from the keyboard keeps the keyboard', (tester) async {
      await pumpClassesToBook(tester, size: size);
      tester.widget<ButtonStyleButton>(classAct('book', 'yoga-1')).focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Your place is booked.'), findsOneWidget, reason: 'the key booked it');
      expect(tester.widget<ButtonStyleButton>(classAct('cancel', 'yoga-1')).focusNode!.hasFocus, isTrue);
    });
  }
}
