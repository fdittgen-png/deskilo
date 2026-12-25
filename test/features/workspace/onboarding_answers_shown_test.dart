// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the creation says about the answers: "usual for a shop" only under a yes, the functions the person spoke about
// first in the two lists, and one row for one business.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/onboarding_flow.dart';

/// The functions listed under [id] ('on' or 'off'), from the first line to the last.
List<String> _listed(WidgetTester tester, String id) {
  final prefix = 'onboarding-functions-$id-';
  final keys = find.descendant(of: find.byKey(ValueKey('onboarding-functions-$id')), matching: find.byType(Row));
  return [
    for (final row in tester.widgetList<Row>(keys))
      if (row.key case ValueKey<String>(:final value) when value.startsWith(prefix)) value.substring(prefix.length),
  ];
}

/// Opens the creation in France and names the business.
Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpWithoutWorkspace(tester, deviceLocale: const Locale('fr', 'FR'));
  await tester.enterText(find.byKey(const ValueKey('onboarding-name')), 'Atelier');
}

void main() {
  testWidgets('"usual for a shop" stands under a yes nobody has changed, an example under everything else', (
    tester,
  ) async {
    await _open(tester);
    await pressKey(tester, 'wizard-next');
    await pressKey(tester, 'wizard-next');
    await pressKey(tester, 'business-kind-shop');
    await pressKey(tester, 'wizard-next');
    expect(find.byKey(const ValueKey('setup-question-keeps_stock-source')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-question-makes_quotes-source')), findsNothing);
    expect(find.byKey(const ValueKey('setup-question-makes_quotes-example')), findsOneWidget);

    await pressKey(tester, 'setup-question-keeps_stock');
    expect(find.byKey(const ValueKey('setup-question-keeps_stock-example')), findsOneWidget);
  });

  testWidgets('the lists begin with what the person spoke about; "Show all" adds the rest', (tester) async {
    await _open(tester);
    await goToConfirm(tester, kind: 'shop');
    final on = _listed(tester, 'on'), off = _listed(tester, 'off');
    expect(on, ['invoicing', 'counterReceipts', 'stockManagement']);
    expect(off, ['customerQuotes', 'salesOrders']);

    await pressKey(tester, 'onboarding-functions-on-all');
    final all = _listed(tester, 'on');
    expect(all.take(on.length), on);
    expect(all.length, greaterThan(8));
  });

  testWidgets('a list nobody spoke about shows its first three', (tester) async {
    await _open(tester);
    await goToConfirm(tester, kind: 'practice');
    expect(_listed(tester, 'on'), ['sessions', 'invoicing']);
    expect(_listed(tester, 'off'), hasLength(3));
  });

  testWidgets('one business is one row that says what it is and what that means', (tester) async {
    await _open(tester);
    await goToConfirm(tester);
    final row = find.byKey(const ValueKey('onboarding-summary-billing'));
    expect(find.descendant(of: row, matching: find.text('One test workspace')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('No real billing')), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-summary-count')), findsNothing);
  });

  testWidgets('a pair keeps its two rows', (tester) async {
    await _open(tester);
    await pressKey(tester, 'wizard-next');
    await pressKey(tester, 'onboarding-shape-pair');
    await goToConfirm(tester);
    expect(find.text('Creates 2 workspaces'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-summary-billing')), findsOneWidget);
  });
}
