// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page outside the desk stands in a column with its navigator: a dialog on
// it darkens the sides of the window as well.
import 'package:deskilo/app/page_frame.dart';
import 'package:deskilo/core/ui/open_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The colour beside the column, or null where nothing is drawn.
Color? _sides(WidgetTester tester) => (tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byKey(const ValueKey('frame')), matching: find.byType(DecoratedBox)))
        .first
        .decoration as BoxDecoration)
    .color;

void main() {
  testWidgets('a dialog darkens the whole window, and the sides are as before once it is closed', (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            KeyedSubtree(key: const ValueKey('frame'), child: framePage('/onboarding', child!, inside: false)),
        home: Builder(
          builder: (context) {
            page = context;
            return const Scaffold();
          },
        ),
      ),
    );
    expect(tester.getSize(find.byType(Scaffold)).width, lessThan(1440));
    final before = _sides(tester);
    showAppDialog<void>(context: page, builder: (_) => const AlertDialog(title: Text('ready'))).ignore();
    await tester.pumpAndSettle();
    final plain = Theme.of(page).scaffoldBackgroundColor;
    expect(_sides(tester), Color.alphaBlend(Colors.black54, plain));
    Navigator.of(tester.element(find.text('ready'))).pop();
    await tester.pumpAndSettle();
    expect(_sides(tester), before);
  });
}
