// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from a quote's line to a service that does not exist yet and back: the last choice of the service opens its
// form, and the line comes back with the service, its price and its unit, and with the quantity that was typed.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/demo_journeys.dart' show pumpDemo;

/// Lets the page and the sheets settle where an animation never ends.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('a service made from a line of a quote is on that line, as a day, beside the quantity typed before', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1432, 1400));
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final quotes = await tester.runAsync(() => container.read(customerQuoteRepositoryProvider).quotes('ws-1'));
    final draft = quotes!.firstWhere((q) => q.status == QuoteStatus.draft);
    container.read(routerProvider).go('/money/quotes/${draft.id}/edit');
    await _settle(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('quote-add-line')));
    await tester.tap(find.byKey(const ValueKey('quote-add-line')));
    await _settle(tester);
    final editor = find.byType(StandaloneLineEditor, skipOffstage: false).last;
    final index = tester.widget<StandaloneLineEditor>(editor).index;
    Finder field(String name) => find.byKey(ValueKey('standalone-line-$index-$name'));
    await tester.ensureVisible(field('quantity'));
    await tester.enterText(field('quantity'), '2');
    await tester.ensureVisible(field('service'));
    await tester.tap(field('service'));
    await _settle(tester);
    await tester.tap(field('service-new').last);
    await _settle(tester);

    await tester.enterText(find.byKey(const ValueKey('services-name')), 'Consulting day');
    await tester.enterText(find.byKey(const ValueKey('services-price')), '450');
    await tester.enterText(find.byKey(const ValueKey('services-duration')), '480');
    await _settle(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('services-save')));
    await tester.tap(find.byKey(const ValueKey('services-save')));
    await _settle(tester);

    final form = tester.widget<StandaloneLineEditor>(find.byType(StandaloneLineEditor, skipOffstage: false).last).form;
    expect(form.serviceId, isNotNull);
    expect(
      (form.description.text, form.quantityField.text, form.unit, form.price.text),
      ('Consulting day', '2', 'day', '450.00'),
    );
  });
}
