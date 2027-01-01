// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages and the lists of quotes and orders offer the step that comes next, and say where the document stands.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _now = DateTime(2026, 10, 5);

const _mugs = StandaloneLine(
  lineId: 'mugs',
  description: 'Mugs',
  quantity: '20',
  unitCode: 'C62',
  unitLabel: 'piece',
  unitPrice: '10',
  supply: 'goods',
);
const _advice = StandaloneLine(
  lineId: 'advice',
  description: 'Advice',
  quantity: '2',
  unitCode: 'DAY',
  unitLabel: 'day',
  unitPrice: '450',
);

/// The quotes and the orders a page is opened over, and their workspace.
typedef _Desk = ({FakeCustomerQuoteRepository quotes, FakeCustomerOrderRepository orders, String workspaceId});

/// Opens [screen] at [width] over what [seed] puts there, with orders and deliveries on.
Future<_Desk> _open(
  WidgetTester tester,
  Widget screen, {
  required Future<void> Function(_Desk) seed,
  double width = 1000,
  int vatPercent = 20,
  Set<WorkspacePermission> permissions = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final quotes = FakeCustomerQuoteRepository(clock: () => _now, vatPercent: vatPercent);
  final orders = FakeCustomerOrderRepository(clock: () => _now, vatPercent: vatPercent)..quoteOf = quotes.forOrder;
  quotes.orderOf = orders.orderOfQuote;
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold()),
      GoRoute(path: '/page', builder: (_, _) => screen),
      GoRoute(path: '/money/quotes/:id/edit', builder: (_, s) => Text('edit-${s.pathParameters['id']}')),
      GoRoute(path: '/money/orders/:id/edit', builder: (_, s) => Text('edit-${s.pathParameters['id']}')),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      goodsDeliveriesProvider.overrideWith((ref, _) async => const []),
      myPermissionsProvider.overrideWithValue(permissions),
      enabledFeaturesSyncProvider.overrideWithValue(const {
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.billingCustomers,
        WorkspaceFeature.customerQuotes,
        WorkspaceFeature.salesOrders,
        WorkspaceFeature.goodsDelivery,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
    // nothing on the empty first page reads the workspace
    ..listen(currentWorkspaceProvider, (_, _) {});
  await _settle(tester);
  final desk = (quotes: quotes, orders: orders, workspaceId: container.read(currentWorkspaceProvider).value!.id);
  await seed(desk);
  router.go('/page');
  await _settle(tester);
  return desk;
}

/// Lets the futures and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A sent quote of [lines], accepted when [accepted].
Future<void> _quote(_Desk desk, List<StandaloneLine> lines, {bool accepted = false, String note = ''}) async {
  desk.quotes.seedSent(
    desk.workspaceId,
    subjectId: 'c-1',
    lines: lines,
    issuedOn: _now,
    validUntil: DateTime(2026, 11, 5),
  );
  if (!accepted) return;
  await desk.quotes.recordDecision(
    desk.workspaceId,
    'quote-1',
    QuoteDecisionInput(accepted: true, revision: 1, decidedOn: _now, source: 'email', evidence: note),
  );
}

/// The words of the filled button of the page's bar.
String _filled(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.descendant(of: find.byType(AppBar), matching: find.byType(FilledButton)),
        matching: find.byType(Text),
      ),
    )
    .data!;

Finder _key(String key) => find.byKey(ValueKey(key));

/// The words of the text [key].
String _textOf(WidgetTester tester, String key) => tester.widget<Text>(_key(key)).data!;

void main() {
  const quotePage = CustomerQuoteScreen(quoteId: 'quote-1');
  const orderPage = CustomerOrderScreen(orderId: 'order-1');

  testWidgets('Amend opens the editor on the draft', (tester) async {
    final desk = await _open(tester, quotePage, seed: (d) => _quote(d, const [_mugs]));
    await tester.tap(_key('quote-more'));
    await _settle(tester);
    await tester.tap(_key('quote-amend'));
    await _settle(tester);
    expect(desk.quotes.calls, contains('amend'));
    expect(find.text('edit-quote-1'), findsOneWidget);
  });

  testWidgets('an amended quote says which revision the customer has, keeps its total and goes on being edited', (tester) async {
    await _open(tester, quotePage, seed: (d) async {
      await _quote(d, const [_mugs]);
      await d.quotes.amend(d.workspaceId, 'quote-1');
    });
    expect(find.text(_en.salesAmendedQuote('2', '1')), findsOneWidget);
    expect(find.text(_en.draftTotalOpen), findsOneWidget, reason: 'the goods of the draft still lack their item');
    expect(_textOf(tester, 'quote-total'), contains('240.00'));
    expect(_filled(tester), 'Go on editing');
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Send revision 2')), findsOneWidget);
  });

  for (final (vatPercent, said) in const [(20, 'Revision 1: €240.00 incl. VAT'), (0, 'Revision 1: €200.00')]) {
    testWidgets('the total of the revision in force names the VAT only when there is some: $vatPercent %', (tester) async {
      await _open(tester, quotePage, vatPercent: vatPercent, seed: (d) async {
        await _quote(d, const [_mugs]);
        await d.quotes.amend(d.workspaceId, 'quote-1');
      });
      expect(_textOf(tester, 'quote-total'), said);
    });

    testWidgets('the same on an order: $vatPercent %', (tester) async {
      await _open(tester, orderPage, vatPercent: vatPercent, seed: (d) async {
        d.orders.seedConfirmed(d.workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: _now);
        await d.orders.amend(d.workspaceId, 'order-1');
      });
      expect(_textOf(tester, 'order-total'), said);
    });
  }

  testWidgets('sending the amended quote asks first (askQuoteSend), then the customer has revision 2', (tester) async {
    final desk = await _open(tester, quotePage, seed: (d) async {
      await _quote(d, const [_advice]);
      await d.quotes.amend(d.workspaceId, 'quote-1');
    });
    await tester.tap(_key('quote-send'));
    await _settle(tester);
    expect(_key('quote-send-question'), findsOneWidget);
    await tester.tap(_key('quote-send-confirm'));
    await _settle(tester);
    expect(desk.quotes.calls, contains('send'));
    expect(_key('quote-amendment'), findsNothing);
    expect(_filled(tester), _en.quoteRecordAnswer);
  });

  testWidgets('the list marks the row of an amended quote and keeps its total with VAT', (tester) async {
    await _open(tester, const CustomerQuotesScreen(), seed: (d) async {
      await _quote(d, const [_mugs]);
      await d.quotes.amend(d.workspaceId, 'quote-1');
    });
    expect(find.text('Revision 2 in draft'), findsOneWidget);
    expect(find.textContaining('240.00'), findsWidgets);
    expect(find.textContaining('200.00'), findsNothing);
  });

  testWidgets('accepted goods become an order first, the invoice beside it; the one correction is setting the quote aside', (tester) async {
    await _open(tester, quotePage, seed: (d) => _quote(d, const [_mugs, _advice], accepted: true, note: 'PO 77 by phone'));
    expect(_filled(tester), _en.quoteMakeOrder);
    expect(find.descendant(of: find.byType(AppBar), matching: find.text(_en.quoteConvert)), findsOneWidget);
    expect(find.text(_en.quoteDecisionNote('PO 77 by phone')), findsOneWidget);
    await tester.tap(_key('quote-more'));
    await _settle(tester);
    expect(find.text(_en.quoteDepositAsk), findsOneWidget, reason: 'the deposit is asked for from the menu');
    expect(_key('quote-more-corrections'), findsOneWidget);
    expect(find.text(_en.quoteSetAsideAction), findsOneWidget);
    expect(find.text(_en.quoteAmend), findsNothing, reason: 'what the customer accepted is not changed');
  });

  testWidgets('the check of the invoice of a quote says what of its goods is still to deliver', (tester) async {
    await _open(tester, quotePage, seed: (d) => _quote(d, const [_mugs], accepted: true));
    await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.text(_en.quoteConvert)));
    await _settle(tester);
    await tester.tap(_key('quote-convert-check'));
    await _settle(tester);
    expect(_textOf(tester, 'quote-convert-accepted'), endsWith('\n20 of 20 still to deliver'));
  });

  testWidgets('accepted services are invoiced first', (tester) async {
    await _open(tester, quotePage, seed: (d) => _quote(d, const [_advice], accepted: true));
    expect(_filled(tester), _en.quoteConvert);
  });

  testWidgets('without the right to issue no step is offered and the page says who can', (tester) async {
    await _open(
      tester,
      quotePage,
      permissions: const {WorkspacePermission.viewFinances},
      seed: (d) => _quote(d, const [_mugs], accepted: true),
    );
    expect(find.descendant(of: find.byType(AppBar), matching: find.byType(FilledButton)), findsNothing);
    expect(find.text(_en.salesNextStepByOthers(_en.quoteMakeOrder)), findsOneWidget);
  });

  group('an order', () {
    /// A confirmed order of [lines].
    Future<void> confirmed(_Desk d, List<StandaloneLine> lines) async =>
        d.orders.seedConfirmed(d.workspaceId, subjectId: 'c-1', lines: lines, orderedOn: _now);

    testWidgets('with goods left is delivered first, with what is left, and says where it stands', (tester) async {
      await _open(tester, orderPage, seed: (d) => confirmed(d, const [_mugs]));
      expect(_filled(tester), 'Deliver · 20 of 20 left');
      expect(find.descendant(of: find.byType(AppBar), matching: find.text(_en.orderInvoice)), findsOneWidget);
      expect(_textOf(tester, 'order-standing'), '0 of 20 delivered · not invoiced');
      await tester.tap(_key('order-deliver'));
      await _settle(tester);
      expect(find.byType(TextField), findsWidgets, reason: 'the delivery sheet is open');
    });

    /// The line of the agreed total in the check of the invoice of an order of [lines].
    Future<String> checked(WidgetTester tester, List<StandaloneLine> lines) async {
      await _open(tester, orderPage, seed: (d) => confirmed(d, lines));
      await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.text(_en.orderInvoice)));
      await _settle(tester);
      await tester.tap(_key('order-invoice-check'));
      await _settle(tester);
      return _textOf(tester, 'order-invoice-accepted');
    }

    testWidgets('its invoice, before the goods left: the check says how much is still to deliver, and asks nothing', (tester) async {
      expect(await checked(tester, const [_mugs]), endsWith('\n20 of 20 still to deliver'));
      expect(tester.widget<FilledButton>(_key('order-invoice-issue')).onPressed, isNotNull);
    });

    testWidgets('the check of an order of services says nothing of delivery', (tester) async {
      expect(await checked(tester, const [_advice]), isNot(contains('deliver')));
    });

    for (final width in const [390.0, 1000.0, 1440.0]) {
      testWidgets('is delivered and invoiced on the same kind of sheet: $width', (tester) async {
        await _open(tester, orderPage, width: width, seed: (d) => confirmed(d, const [_mugs]));

        /// Where the sheet the button [words] opens stands, by the place of its first line.
        Future<double> opened(String words, Finder first) async {
          await tester.tap(find.text(words).last);
          await _settle(tester);
          final x = tester.getTopLeft(first).dx;
          Navigator.of(tester.element(first)).pop();
          await _settle(tester);
          return x;
        }

        final delivery = await opened('Deliver · 20 of 20 left', _key('goods-deliver-when-where'));
        final invoice = await opened(_en.orderInvoice, find.text(_en.orderInvoiceIntro));
        expect(delivery, invoice);
      });
    }

    testWidgets('of services alone is invoiced first and says nothing of delivery', (tester) async {
      await _open(tester, orderPage, seed: (d) => confirmed(d, const [_advice]));
      expect(_filled(tester), _en.orderInvoice);
      expect(_textOf(tester, 'order-standing'), 'Not invoiced');
    });

    testWidgets('being amended names both revisions and goes on being edited; its total stays', (tester) async {
      await _open(tester, orderPage, seed: (d) async {
        await confirmed(d, const [_mugs]);
        await d.orders.amend(d.workspaceId, 'order-1');
      });
      expect(find.text(_en.salesAmendedOrder('2', '1')), findsOneWidget);
      expect(_textOf(tester, 'order-total'), contains('240.00'));
      expect(_filled(tester), 'Go on editing');
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('Confirm revision 2')), findsOneWidget);
    });

    testWidgets('Amend opens the editor on the draft', (tester) async {
      await _open(tester, orderPage, seed: (d) => confirmed(d, const [_mugs]));
      await tester.tap(_key('order-more'));
      await _settle(tester);
      await tester.tap(_key('order-amend'));
      await _settle(tester);
      expect(find.text('edit-order-1'), findsOneWidget);
    });

    testWidgets('stands on its card in the list as on its page; in the table its state is one word', (tester) async {
      await _open(tester, const CustomerOrdersScreen(), width: 390, seed: (d) => confirmed(d, const [_mugs]));
      expect(find.text('0 of 20 delivered · not invoiced'), findsOneWidget);
      await _open(tester, const CustomerOrdersScreen(), width: 1440, seed: (d) => confirmed(d, const [_mugs]));
      expect(find.text('0 of 20 delivered · not invoiced'), findsNothing);
      expect(find.widgetWithText(StatusChip, _en.orderStatusConfirmed), findsOneWidget);
    });
  });
}
