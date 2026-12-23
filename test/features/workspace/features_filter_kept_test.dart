// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is typed into the search of the features stays when the window gets narrower and wider again: the page then shows
// a list with a search of its own, and the table afterwards.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/features.dart';

void main() {
  /// Gives the window the size [width] by [height].
  Future<void> resize(WidgetTester tester, double width, double height) async {
    tester.view.physicalSize = Size(width, height);
    await tester.pumpAndSettle();
  }

  /// What stands in the one search field of the page.
  String typed(WidgetTester tester) => tester.widget<EditableText>(find.byType(EditableText)).controller.text;

  testWidgets('the typed search survives a narrow window and comes back in the table', (tester) async {
    await pumpFeatures(tester, size: const Size(1440, 900));
    await tester.enterText(find.byType(EditableText), 'VAT manage');
    await tester.pumpAndSettle();
    final shown = find.byWidgetPredicate((w) => switch (w.key) {
      ValueKey<String>(:final value) => value.startsWith('records-row-'),
      _ => false,
    });
    expect(shown, findsOneWidget);

    await resize(tester, 390, 844);
    expect(typed(tester), 'VAT manage');
    expect(find.byKey(const ValueKey('feature-vatManagement')), findsOneWidget);
    expect(find.byKey(const ValueKey('feature-seriesBooking')), findsNothing);

    await resize(tester, 1440, 900);
    expect(typed(tester), 'VAT manage');
    expect(shown, findsOneWidget);
  });
}
