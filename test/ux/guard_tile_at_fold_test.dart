// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The 48 dp guard measures a switch row by the row, also while the edge of
// the page's scroll crosses the row: what shows of it is under 48 dp and its
// switch waits below the fold, yet the row is the target. A switch that
// stands alone, without a row that names it, is still reported.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'experience_guards.dart';

Widget _page({required double above, required Widget control}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: Column(
        children: [
          SizedBox(height: above),
          control,
          const SizedBox(height: 400),
        ],
      ),
    ),
  ),
);

Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(600, 400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(page);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a switch row the fold crosses is measured by the row', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    // The row starts 28 dp above the fold: its switch is below it.
    await _pump(
      tester,
      _page(
        above: 372,
        control: SwitchListTile(
          title: const Text('Push notifications'),
          subtitle: const Text('Optional.\nOff, nothing is sent.\nOn, it is.'),
          value: true,
          onChanged: (_) {},
        ),
      ),
    );
    expect(guardProblems(tester, width: 600), isEmpty);
    semantics.dispose();
  });

  testWidgets('a switch with no row around it is still reported', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      _page(above: 100, control: Switch(value: true, onChanged: (_) {})),
    );
    expect(guardProblems(tester, width: 600), contains('unnamed control'));
    semantics.dispose();
  });
}
