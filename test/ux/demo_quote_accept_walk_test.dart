// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4853 -- the owner's walk: a new two-line quote for Nordlicht GmbH (a German business, reverse-charged), sent,
// opened and its acceptance recorded. The answer is kept and the page shows the quote accepted; no part fails, also
// when the page under the open panel is built again (the window changes size) before the answer is recorded.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/backend/open_requests.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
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

const _lines = [
  StandaloneLine(
    description: 'Consulting test',
    quantity: '2.5',
    unitCode: 'hour',
    unitLabel: 'h',
    unEceCode: 'HUR',
    unitPrice: '100',
  ),
  StandaloneLine(
    description: 'Setup',
    quantity: '3',
    unitCode: 'hour',
    unitLabel: 'h',
    unEceCode: 'HUR',
    unitPrice: '33.33',
  ),
];

/// Saves and sends the owner's quote through the Demo's own commands; its id.
Future<String> _sendOwnersQuote(WidgetTester tester, ProviderContainer container) async {
  final commands = container.read(customerQuoteCommandProvider);
  final saved = await tester.runAsync(
    () => commands.saveDraft(
      'ws-1',
      input: const QuoteDraftInput(subjectId: 'demo-customer-nordlicht', lines: _lines),
      first: FirstSave((input) => input.content),
    ),
  );
  final made = (saved! as CommandDone<QuoteSaved>).value;
  final sent = await tester.runAsync(
    () => commands.send('ws-1', made.quoteId, revision: made.revision, version: made.version),
  );
  expect(sent, isA<CommandDone<QuoteSent>>());
  return made.quoteId;
}

void main() {
  testWidgets('the acceptance of a two-line quote for Nordlicht GmbH is recorded and the page shows it', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final id = await _sendOwnersQuote(tester, container);
    container.read(routerProvider).go('/money/quotes/$id');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-record-answer')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-decision-submit')));
    await _settle(tester);
    expect(tester.takeException(), isNull);
    final quote = await tester.runAsync(
      () => container.read(customerQuoteProvider((workspaceId: 'ws-1', quoteId: id)).future),
    );
    expect(quote!.status, QuoteStatus.accepted);
    expect(find.byKey(const ValueKey('quote-record-answer')), findsNothing);
  });

  testWidgets('the page under the open answer panel is built again: the panel stays whole and the acceptance is kept',
      (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final id = await _sendOwnersQuote(tester, container);
    container.read(routerProvider).go('/money/quotes/$id');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-record-answer')));
    await _settle(tester);
    // a phone's width and back: the shell builds the quote page again under the open task
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      tester.view.physicalSize = size;
      await _settle(tester);
    }
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('quote-decision-submit')));
    await _settle(tester);
    expect(tester.takeException(), isNull);
    final quote = await tester.runAsync(
      () => container.read(customerQuoteProvider((workspaceId: 'ws-1', quoteId: id)).future),
    );
    expect(quote!.status, QuoteStatus.accepted);
    expect(find.byKey(const ValueKey('quote-decision-submit')), findsNothing, reason: 'the panel closed');
    expect(find.byKey(const ValueKey('quote-record-answer')), findsNothing);
  });
}
