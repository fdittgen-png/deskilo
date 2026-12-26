// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit that stands on a quote and on its order, read from their pages over the Demo's own money: what is said
// of it, the invoice it opens, and the rest that is invoiced less it.
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _home = demoFirstSpaceId;

/// Lets the futures and frames of one interaction finish: a few bounded pumps. The Demo was read in real time, and so are
/// its answers.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await _settle(tester);
  await tester.tap(target);
  await _settle(tester);
}

/// Scrolls the quote's page down to its deposit.
Future<void> _toDeposit(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('quote-deposit')),
    200,
    scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
  );
  await _settle(tester);
}

/// The words inside the part of the page that has [key].
Finder _in(String key, String words) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining(words));

/// The Demo's reference business, its accepted quote with a paid deposit, and the app that shows its pages.
class _Business {
  _Business._(this.fixture, this.container, this.quote);

  final DemoFixture fixture;
  final ProviderContainer container;
  final CustomerQuote quote;

  /// The Demo's quotes, whose deposits are asked as the server does.
  FakeCustomerQuoteRepository get quotes => container.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;

  /// Reads the business in the time of the test, before a page is pumped.
  static Future<_Business> open(WidgetTester tester) async {
    late final _Business business;
    await tester.runAsync(() async {
      final fixture = DemoFixture.build();
      final container = ProviderContainer(
        overrides: [...demoOverrides(fixture), dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries())],
      )..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      final quotes = await container.read(customerQuoteRepositoryProvider).quotes(_home);
      business = _Business._(fixture, container, quotes.singleWhere((q) => q.deposit != null));
    });
    addTearDown(business.container.dispose);
    return business;
  }

  /// Gives the paid deposit back whole and asks [ask] again, which nobody has paid.
  Future<QuoteDeposit> askUnpaid(WidgetTester tester, DepositAsk ask) async {
    late final QuoteDeposit asked;
    await tester.runAsync(() async {
      final money = fixture.space(DemoSpaceKey.home).money;
      final deposit = money.invoices.firstWhere((i) => i.id == quote.deposit!.invoiceId);
      await money.standaloneInvoiceCommands.issueCreditNote(
        workspaceId: _home,
        invoiceId: deposit.id,
        requestId: 'given-back',
        lines: [for (final l in deposit.lines) (lineId: l.commercialLineId!, quantity: '1')],
      );
      final prepared = await quotes.deposits.prepare(_home, quote.id, ask: ask, dueOn: DateTime(2030));
      await quotes.deposits.issue(_home, quote.id, draftRevision: prepared.draftRevision, requestId: 'asked-again');
      asked = (await quotes.quote(_home, quote.id)).deposit!;
    });
    return asked;
  }

  /// Shows [page] at [width] with text a third larger; an invoice opens as its id.
  Future<void> show(WidgetTester tester, Widget page, double width) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => page),
        GoRoute(path: '/invoices/:id', builder: (_, state) => Scaffold(body: Text('invoice ${state.pathParameters['id']}'))),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: Size(width, 900),
      textScale: 1.3,
      frame: (app) => UncontrolledProviderScope(container: container, child: app),
    );
    await _settle(tester);
  }
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('a quote says its paid deposit, whose invoice opens from it ($width)', (tester) async {
      final business = await _Business.open(tester);
      final deposit = business.quote.deposit!;
      await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), width);
      await _toDeposit(tester);
      const card = 'quote-deposit';
      expect(_in(card, '1,121.04'), findsOneWidget);
      expect(_in(card, 'Paid on'), findsOneWidget);
      expect(_in(card, deposit.number), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, 'quote-deposit-open');
      expect(find.text('invoice ${deposit.invoiceId}'), findsOneWidget);
    });

    testWidgets('the rest is invoiced: the deduction stands below the agreed lines, then what remains ($width)', (tester) async {
      final business = await _Business.open(tester);
      await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), width);
      expect(find.text('Invoice this quote'), findsNothing);
      expect(find.text('Invoice the rest'), findsOneWidget);
      await _tap(tester, 'quote-convert');
      await _tap(tester, 'quote-convert-check');
      const card = 'quote-convert-document';
      final deduction = _in(card, 'Less deposit invoice no. ${business.quote.deposit!.number}');
      expect(deduction, findsOneWidget);
      expect(
        tester.getTopLeft(deduction).dy,
        greaterThan(tester.getTopLeft(_in(card, 'Fit-out of two offices')).dy),
        reason: 'the agreed lines come first',
      );
      for (final amount in ['3,114.00', '934.20', '2,179.80', '435.96', '2,615.76']) {
        expect(_in(card, amount), findsOneWidget, reason: amount);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the order of the quote says the deposit too, and its invoice is the rest ($width)', (tester) async {
      final business = await _Business.open(tester);
      late final String orderId;
      await tester.runAsync(() async {
        final made = await business.container.read(customerOrderRepositoryProvider).fromQuote(_home, business.quote.id);
        orderId = made.orderId;
        final orders = business.container.read(customerOrderCommandProvider);
        final draft = (await orders.read(_home, orderId))?.draft;
        if (draft != null) await orders.confirm(_home, orderId, revision: draft.revision, version: draft.draftVersion);
      });
      await business.show(tester, CustomerOrderScreen(orderId: orderId), width);
      expect(_in('order-deposit', '1,121.04'), findsOneWidget);
      expect(_in('order-deposit', 'Paid on'), findsOneWidget);
      expect(find.text('Invoice the rest'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a deposit nobody has paid says what is due and when', (tester) async {
    final business = await _Business.open(tester);
    await business.askUnpaid(tester, const DepositAmount(50000));
    await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), 390);
    await _toDeposit(tester);
    expect(_in('quote-deposit', '500.00'), findsWidgets);
    expect(_in('quote-deposit', 'Not paid yet'), findsOneWidget);
    expect(_in('quote-deposit', 'Paid on'), findsNothing);
  });
}
