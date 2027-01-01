// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5837 -- "Amend" on a confirmed order or a sent quote opens the editor with its customer and its lines, however long the
// server takes to answer; without an answer, or without a draft, the page says so and leads on.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _aprons = StandaloneLine(
  description: 'Linen apron',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '24',
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// What the server does with the next reading of a document.
class _Line {
  Completer<void>? held;
  bool gone = false;

  Future<void> answer() async {
    await held?.future;
    if (gone) throw TimeoutException('no connection');
  }
}

class _Orders extends FakeCustomerOrderRepository {
  _Orders(this.line) : super(clock: () => DateTime(2026, 11, 21));
  final _Line line;

  @override
  Future<CustomerOrder> orderById(String workspaceId, String orderId) async {
    await line.answer();
    return super.orderById(workspaceId, orderId);
  }
}

class _Quotes extends FakeCustomerQuoteRepository {
  _Quotes(this.line) : super(clock: () => DateTime(2026, 11, 21));
  final _Line line;

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async {
    await line.answer();
    return super.quote(workspaceId, quoteId);
  }
}

/// One of the two documents that are amended, and the keys of its pages.
typedef _Document = ({String kind, String address, String save});

const _order = (kind: 'order', address: '/money/orders/order-1', save: 'order-save-draft');
const _quote = (kind: 'quote', address: '/money/quotes/quote-1', save: 'quote-save-draft');

/// Opens the page of a document that is in force, over a server that answers as the returned line says.
Future<_Line> _open(WidgetTester tester, _Document document, {bool editor = false}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final line = _Line();
  final orders = _Orders(line);
  final quotes = _Quotes(line);
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('start'))),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => CustomerOrderScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/money/orders/:id/edit', builder: (_, s) => CustomerOrderEditorScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/money/quotes/:id', builder: (_, s) => CustomerQuoteScreen(quoteId: s.pathParameters['id']!)),
      GoRoute(path: '/money/quotes/:id/edit', builder: (_, s) => CustomerQuoteEditorScreen(quoteId: s.pathParameters['id']!)),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.text('start')));
  final reading = container.listen(currentWorkspaceProvider, (_, _) {});
  await _settle(tester);
  final workspaceId = reading.read().value!.id;
  reading.close();
  customers.seed(workspaceId, _lumi);
  orders.seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_aprons], orderedOn: DateTime(2026, 11, 16));
  quotes.seedSent(workspaceId, subjectId: 'c-1', lines: const [_aprons], issuedOn: DateTime(2026, 11, 16), validUntil: DateTime(2026, 12, 16));
  router.go(editor ? '${document.address}/edit' : document.address);
  await _settle(tester);
  return line;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Chooses Amend behind the page's More.
Future<void> _amend(WidgetTester tester, _Document document) async {
  await tester.tap(find.byKey(ValueKey('${document.kind}-more')));
  await _settle(tester);
  await tester.tap(find.byKey(ValueKey('${document.kind}-amend')));
  await _settle(tester);
}

/// Whether Save draft can be pressed.
bool _saves(WidgetTester tester, _Document document) {
  final button = find.byKey(ValueKey(document.save));
  if (button.evaluate().isEmpty) return false;
  return tester.widget<ButtonStyleButton>(button).onPressed != null;
}

final _apron = find.widgetWithText(TextField, 'Linen apron');

void main() {
  for (final document in [_order, _quote]) {
    group('the ${document.kind}', () {
      testWidgets('opens in the editor with its lines, when the server is quick', (tester) async {
        await _open(tester, document);
        await _amend(tester, document);
        expect(_apron, findsOneWidget);
        expect(_saves(tester, document), isTrue);
      });

      testWidgets('opens in the editor with its lines, when the server takes its time', (tester) async {
        final line = await _open(tester, document);
        final held = line.held = Completer<void>();
        await _amend(tester, document);
        // the page waits: nothing empty to fill in is shown
        expect(find.byKey(ValueKey('${document.kind}-composer')), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        held.complete();
        await _settle(tester);
        expect(_apron, findsOneWidget);
        expect(_saves(tester, document), isTrue);
      });

      testWidgets('says that it could not be read, and is there after Try again', (tester) async {
        final line = await _open(tester, document);
        line.gone = true;
        await _amend(tester, document);
        expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
        expect(find.byKey(ValueKey('${document.kind}-composer')), findsNothing);
        line.gone = false;
        await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
        await _settle(tester);
        expect(_apron, findsOneWidget);
        expect(_saves(tester, document), isTrue);
      });

      testWidgets('without a draft says so and leads to its page', (tester) async {
        await _open(tester, document, editor: true);
        expect(find.byKey(ValueKey('${document.kind}-composer')), findsNothing);
        expect(find.byKey(ValueKey(document.save)), findsNothing);
        await tester.tap(find.byKey(ValueKey('${document.kind}-no-draft-open')));
        await _settle(tester);
        expect(find.byKey(ValueKey('${document.kind}-more')), findsOneWidget);
      });
    });
  }
}
