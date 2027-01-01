// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 (B) -- the walk behind demo_freelancer_walk_test.dart (a phone) and
// demo_freelancer_desk_walk_test.dart (a desk): Bruno enters Kessler Conseil
// from My spaces, finds the entries of a business with no places on its
// overview (never the booking hub), and each one reaches its page with that
// business's own records: the quote his customer accepted, the three
// customers with no account, and the invoices he issued. #5012 -- his project
// stands in Sales, its dated work on his calendar, and its recorded time and
// the hosting it sold become one invoice draft, named after the project.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/screens/demo_journeys.dart' show enterFromMyPlaces, pumpDemo;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

bool _text(String text) =>
    find.textContaining(text, skipOffstage: false).evaluate().isNotEmpty;

Future<void> walkKessler(WidgetTester tester, Size size) async {
  await pumpDemo(
    tester,
    persona: DemoPersona.member,
    openHub: false,
    size: size,
  );
  final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
  await enterFromMyPlaces(tester, 'ws-10');
  await _settle(tester);

  expect(
    router.routeInformationProvider.value.uri.path,
    isNot('/reserve'),
    reason: 'a business with no places does not open on the booking hub',
  );
  final entries = find.byKey(const ValueKey('business-entries'));
  expect(entries, findsOneWidget);
  for (final key in ['quotes', 'engagements', 'customers', 'invoices', 'new-invoice', 'me']) {
    expect(
      find.byKey(ValueKey('business-entry-$key')),
      findsOneWidget,
      reason: key,
    );
  }

  // Each entry leads to its page, with this business's own records.
  Future<void> open(String key, String path) async {
    router.go('/');
    await _settle(tester);
    final entry = find.byKey(ValueKey('business-entry-$key'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await _settle(tester);
    expect(router.routeInformationProvider.value.uri.path, path, reason: key);
  }

  await open('quotes', '/money/quotes');
  // #4492 — one card on a phone, two columns of the records table on a desk
  expect(
    // #4996 -- numbered from the business's own quotation series (QUO-<year>-0001)
    find.textContaining(RegExp(r'QUO-\d{4}-0001'), skipOffstage: false).evaluate().isNotEmpty &&
        _text('Domaine des Aires'),
    isTrue,
  );
  expect(_text('€642.00'), isTrue, reason: 'the accepted revision 2, VAT included');
  await open('customers', '/money/customers');
  for (final name in ['Domaine des Aires', 'Chiara', 'Lindner Beratung']) {
    expect(_text(name), isTrue, reason: name);
  }
  // the training engagement: done before its invoice, its history whole
  await open('engagements', '/money/engagements');
  expect(_text('3 days · Training day') || _text('Training day'), isTrue);
  expect(_text('Done'), isTrue);
  await tester.tap(find.textContaining('Training day').first);
  await _settle(tester);
  expect(find.byKey(const ValueKey('engagement-step-row-3')), findsOneWidget, reason: 'ordered, started, done');
  expect(find.byKey(const ValueKey('engagement-no-invoice')), findsOneWidget, reason: 'nothing was invoiced yet');
  await open('invoices', '/invoices');
  // the EUR 60.00 invoice is open under its customer; the EUR 108.00 one and the EUR 1,800.00 one of the project's
  // order were received, all in the business's own euros
  await _settle(tester);
  await _settle(tester);
  expect(_text('Chiara BERNARD'), isTrue);
  expect(_text('€60.00'), isTrue);
  expect(_text('€1,908.00'), isTrue);

  // #5012 -- the project in Sales; its dated work on the calendar, in its own section; Invoice offers the recorded time
  // and the hosting sold, both ticked, and Create draft opens the invoice editor over the draft
  router.go('/money/projects');
  await _settle(tester);
  expect(_text('Vineyard website'), isTrue, reason: 'the project stands in Sales');
  router.go('/calendar?board=mine&view=month&mode=list');
  await _settle(tester);
  expect(find.bySemanticsLabel(RegExp('^Review')), findsWidgets,
      reason: 'the review planned tomorrow at 09:00 is on the calendar');
  expect(find.bySemanticsLabel(RegExp('^Hosting')), findsNothing, reason: 'a sale with no hour stays off');
  router.go('/money/projects/kessler-project-website');
  await _settle(tester);
  // its order and the purchase order of its printer stand with their invoice and bill, and each opens its own page
  for (final (id, path) in [
    ('order-1', '/money/orders/order-1'),
    ('invoice-KC-2026-0004', '/invoices/invoice-KC-2026-0004'),
    ('kessler-order-printer', '/money/purchase-orders/order/kessler-order-printer'),
    ('kessler-bill-printer', '/money/purchases/doc/kessler-bill-printer'),
  ]) {
    final line = find.byKey(ValueKey('project-document-$id'));
    expect(line, findsOneWidget, reason: id);
    await tester.ensureVisible(line);
    await _settle(tester);
    await tester.tap(line);
    await _settle(tester);
    expect(router.routerDelegate.currentConfiguration.last.matchedLocation, path, reason: id);
    expect(tester.takeException(), isNull, reason: id);
    router.go('/money/projects/kessler-project-website');
    await _settle(tester);
  }
  final invoice = find.byKey(const ValueKey('project-invoice'));
  await tester.ensureVisible(invoice);
  await _settle(tester);
  await tester.tap(invoice);
  await _settle(tester);
  final create = find.byKey(const ValueKey('project-choice-create'));
  expect(create, findsOneWidget, reason: 'the work is chosen before anything is written');
  expect(find.byType(StandaloneInvoiceScreen), findsNothing);
  await tester.ensureVisible(create);
  await tester.tap(create);
  await _settle(tester);
  await _settle(tester);
  expect(find.byType(StandaloneInvoiceScreen), findsOneWidget, reason: 'the invoice editor opens over the draft');
  expect(_text('Vineyard website · Design'), isTrue, reason: 'the two hours recorded');
  expect(_text('Vineyard website · Hosting'), isTrue, reason: 'the hosting sold');
  expect(_text('Vineyard website · Review'), isFalse, reason: 'a planned review is not invoiced');
}
