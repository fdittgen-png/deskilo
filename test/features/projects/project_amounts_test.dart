// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The amounts of a project follow the currency of the business and are added exactly: what a form takes, what an entry
// says and what the page adds up.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

Future<void> _type(WidgetTester tester, String field, String text) => tester.enterText(
  find.descendant(of: find.byKey(ValueKey('project-field-$field')), matching: find.byType(TextField)),
  text,
);

/// The page of the project over [entries], in [currency].
Future<FakeProjectDoor> _page(WidgetTester tester, String currency, {List<Map<String, Object?>> entries = const []}) async {
  final door = FakeProjectDoor(entries: [...entries]);
  await pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', currency: currency);
  return door;
}

void main() {
  for (final (currency, wrong, right, words) in const [
    ('JPY', '80.5', '80', 'Enter a positive whole amount'),
    ('EUR', '80.555', '80.55', 'Enter a positive amount with at most 2 decimals'),
    ('TND', '80.5555', '80.555', 'Enter a positive amount with at most 3 decimals'),
  ]) {
    testWidgets('a price in $currency takes the decimals of the currency', (tester) async {
      final door = await _page(tester, currency);
      await tester.tap(find.byKey(const ValueKey('project-add-sale')));
      await settle(tester);
      await _type(tester, 'label', 'Hosting');
      await _type(tester, 'sell', wrong);
      await tester.tap(find.byKey(const ValueKey('project-editor-save')));
      await settle(tester);
      expect(find.text(words), findsOneWidget);
      expect(door.callsOf('add'), isEmpty);

      await _type(tester, 'sell', right);
      await tester.tap(find.byKey(const ValueKey('project-editor-save')));
      await settle(tester);
      expect(door.callsOf('add').single.$2['sell'], right, reason: 'an amount travels as text');
    });
  }

  testWidgets('a dinar shows its three decimals on the entry and in the total', (tester) async {
    await _page(tester, 'TND', entries: [entry('s-1', 'Sale', sell: 80.555), entry('s-2', 'Sale', sell: 0.005)]);
    expect(find.textContaining('80.555'), findsOneWidget);
    expect(find.textContaining('80.560'), findsOneWidget);
  });

  testWidgets('0.1 and 0.2 are 0.30', (tester) async {
    await _page(tester, 'EUR', entries: [entry('s-1', 'Sale', sell: 0.1), entry('s-2', 'Sale', sell: 0.2)]);
    expect(find.textContaining('€0.30'), findsOneWidget);
  });

  testWidgets('the sum of 200 entries is the sum of the cents they show', (tester) async {
    // ten minutes at 80.00 are 13.33 each; unrounded, 200 of them would read 2,666.67
    await _page(tester, 'EUR', entries: [for (var i = 0; i < 200; i++) entry('t-$i', 'Time', minutes: 10)]);
    expect(find.textContaining('€2,666.00'), findsOneWidget);
  });

  testWidgets('a yen amount from before with a decimal is shown whole, in the entry and in the total', (tester) async {
    await _page(tester, 'JPY', entries: [entry('s-1', 'Sale', sell: 80.5), entry('s-2', 'Sale', sell: 20)]);
    expect(find.textContaining('80.5 JPY'), findsOneWidget);
    expect(find.textContaining('100.5 JPY'), findsOneWidget);
  });
}
