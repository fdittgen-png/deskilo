// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4817 -- a draft quote edited and left without saving asks first: the quote page's own Send would otherwise send the
// draft as it was last saved (2 x 100 where the form said 3). Keep editing stays; a draft left unchanged leaves at once.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/demo_journeys.dart' show pumpDemo;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _openDraft(WidgetTester tester) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final quotes = await tester.runAsync(() => container.read(customerQuoteRepositoryProvider).quotes('ws-1'));
  final draft = quotes!.firstWhere((q) => q.status == QuoteStatus.draft);
  container.read(routerProvider).go('/money/quotes/${draft.id}/edit');
  await _settle(tester);
}

void main() {
  testWidgets('leaving a draft with an edited quantity asks first; Keep editing stays in the editor', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1432, 735));
    await _openDraft(tester);
    final quantity = find.byKey(const ValueKey('standalone-line-0-quantity'));
    await tester.ensureVisible(quantity);
    await tester.enterText(quantity, '3');
    await _settle(tester);
    // the form says what its lines come to as entered, before VAT
    expect(find.byKey(const ValueKey('quote-net-so-far'), skipOffstage: false), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quote-editor-close')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-editor-close')), findsOneWidget, reason: 'still in the editor');
  });

  testWidgets('a draft opened and left unchanged leaves at once', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1432, 735));
    await _openDraft(tester);
    await tester.tap(find.byKey(const ValueKey('quote-editor-close')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('quote-editor-close')), findsNothing);
  });
}
