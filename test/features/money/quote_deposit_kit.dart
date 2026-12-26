// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's reference business and its quote with a deposit, for the tests that read the deposit on the pages.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show WorkspacePermission, myPermissionsProvider;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The Demo's reference business.
const depositHome = demoFirstSpaceId;

/// Lets the futures and frames of one interaction finish: a few bounded pumps. The Demo was read in real time, and so are
/// its answers.
Future<void> settleDeposit(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key], brought into view first.
Future<void> tapDeposit(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await settleDeposit(tester);
  await tester.tap(target);
  await settleDeposit(tester);
}

/// Scrolls the quote's page down to its deposit.
Future<void> scrollToDeposit(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('quote-deposit')),
    200,
    scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
  );
  await settleDeposit(tester);
}

/// The words inside the part of the page that has [key].
Finder inDeposit(String key, String words) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining(words));

/// The Demo's reference business, its accepted quote with a paid deposit, and the app that shows its pages.
class DepositBusiness {
  DepositBusiness._(this.fixture, this.container, this.quote);

  final DemoFixture fixture;
  final ProviderContainer container;
  final CustomerQuote quote;

  /// The Demo's quotes, whose deposits are asked as the server does.
  FakeCustomerQuoteRepository get quotes => container.read(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository;

  /// Reads the business in the time of the test, before a page is pumped; the person has [permissions], by default the
  /// owner's.
  static Future<DepositBusiness> open(WidgetTester tester, {Set<WorkspacePermission>? permissions}) async {
    late final DepositBusiness business;
    await tester.runAsync(() async {
      final fixture = DemoFixture.build();
      final container = ProviderContainer(
        overrides: [
          ...demoOverrides(fixture),
          dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
          if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
        ],
      )..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      final quotes = await container.read(customerQuoteRepositoryProvider).quotes(depositHome);
      business = DepositBusiness._(fixture, container, quotes.singleWhere((q) => q.deposit != null));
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
        workspaceId: depositHome,
        invoiceId: deposit.id,
        requestId: 'given-back',
        lines: [for (final l in deposit.lines) (lineId: l.commercialLineId!, quantity: '1')],
      );
      final prepared = await quotes.deposits.prepare(depositHome, quote.id, ask: ask, dueOn: DateTime(2030));
      await quotes.deposits.issue(depositHome, quote.id, draftRevision: prepared.draftRevision, requestId: 'asked-again');
      asked = (await quotes.quote(depositHome, quote.id)).deposit!;
    });
    return asked;
  }

  /// The Demo's own money of the business, for what a test needs to have happened before.
  DemoMoney get money => fixture.space(DemoSpaceKey.home).money;

  /// Pays [cents] of [deposit]; [waits] leaves the payment to a second person.
  Future<void> pay(WidgetTester tester, QuoteDeposit deposit, int cents, {bool waits = false}) => tester.runAsync(() async {
    final invoice = money.invoices.firstWhere((i) => i.id == deposit.invoiceId);
    money.matchPolicyConfigured = waits;
    await money.invoiceCommands.matchInvoice(
      invoiceId: invoice.id,
      paymentLedgerId: money.seedPayment(invoice.memberId, cents),
      resolution: cents < deposit.dueCents ? MatchResolution.underAccepted : MatchResolution.exact,
      note: 'Paid by transfer',
    );
  });

  /// The invoice of the quote's deposit as it stands now.
  Invoice get depositInvoice => money.invoices.firstWhere((i) => i.id == quote.deposit!.invoiceId);

  /// Invoices the rest of the quote: the final invoice, which takes the deposit off.
  Future<Invoice> invoiceRest(WidgetTester tester) async {
    late final Invoice rest;
    await tester.runAsync(() async {
      final day = DateTime(2030);
      final prepared = await quotes.prepareConversion(depositHome, quote.id, serviceDate: day, dueOn: day);
      final made = await quotes.convert(
        depositHome,
        quote.id,
        draftRevision: prepared.draftRevision,
        requestId: 'the-rest',
      );
      rest = money.invoices.firstWhere((i) => i.id == made.invoiceId);
    });
    return rest;
  }

  /// The confirmed order made from the quote.
  Future<String> orderOfQuote(WidgetTester tester) async {
    late final String orderId;
    await tester.runAsync(() async {
      final made = await container.read(customerOrderRepositoryProvider).fromQuote(depositHome, quote.id);
      orderId = made.orderId;
      final orders = container.read(customerOrderCommandProvider);
      final draft = (await orders.read(depositHome, orderId))?.draft;
      if (draft != null) await orders.confirm(depositHome, orderId, revision: draft.revision, version: draft.draftVersion);
    });
    return orderId;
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
    await settleDeposit(tester);
  }
}
