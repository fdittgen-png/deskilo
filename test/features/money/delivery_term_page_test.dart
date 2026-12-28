// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term of a quote and an order as a person meets it: chosen with its place, kept by the save, carried to the
// order, shown on the pages, taken away again, and said at its field when it cannot be saved.
import 'package:deskilo/core/demo/data/demo_document_handover.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/navigation/routes.dart' show newQuoteId;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/delivery_term.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
final _en = AppLocalizationsEn();
final _now = DateTime(2026, 12, 21);
const _term = ValueKey('document-delivery-term');
const _place = ValueKey('document-delivery-term-place');

const _beans = StandaloneLine(
  description: 'Beans',
  quantity: '5',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
  itemId: 'item-beans',
);

/// Quotes whose next save is refused with [refuses], as a later server could refuse what this app lets pass.
class _Quotes extends FakeCustomerQuoteRepository {
  _Quotes() : super(clock: () => _now);

  String? refuses;

  @override
  Future<QuoteSaved> saveDraft(
    String workspaceId, {
    required QuoteDraftInput input,
    String? quoteId,
    int? expectedVersion,
  }) {
    if (refuses case final fact?) {
      refuses = null;
      throw QuoteRefusal(QuoteRefusalKind.incomplete, missing: [fact]);
    }
    return super.saveDraft(workspaceId, input: input, quoteId: quoteId, expectedVersion: expectedVersion);
  }
}

/// One space with one customer, whose goods are collected when a document does not say it.
class _Space {
  _Space() {
    customers.seed(
      _ws,
      const BillingParty(
        subjectId: 'c-1',
        revision: 1,
        draft: BillingPartyDraft(
          company: 'Atelier Lumi',
          street: '1 rue du Port',
          postalCode: '34120',
          city: 'Pezenas',
          countryCode: 'FR',
        ),
      ),
    );
    final rules = DemoDocumentHandover(
      goodsDelivered: () => true,
      businessMode: () => DeliveryMode.pickup,
      addressesOf: customers.documentAddresses,
    );
    quotes.handover = rules;
    orders
      ..handover = rules
      ..quoteOf = quotes.forOrder
      ..handoverOfQuote = quotes.handoverOf;
  }

  final customers = FakeBillingCustomerRepository();
  final orders = FakeCustomerOrderRepository(clock: () => _now);
  final quotes = _Quotes();

  /// Saves a new quote of beans with [term]; its identity.
  Future<String> quote([DeliveryTerm? term]) async {
    final handover = const DocumentHandover().withMode(DeliveryMode.pickup);
    final saved = await quotes.saveDraft(
      _ws,
      input: QuoteDraftInput(
        subjectId: 'c-1',
        lines: const [_beans],
        header: QuoteHeader(handover: term == null ? handover : handover.withTerm(term)),
      ),
    );
    return saved.quoteId;
  }

  /// The working draft of the quote [id].
  Future<QuoteRevision> draft(String id) async => (await quotes.quote(_ws, id)).draft!;
}

/// Opens [page] at desk width, with goods deliveries on or off.
Future<void> _pump(WidgetTester tester, Widget page, _Space space, {bool deliveries = true}) async {
  tester.view.physicalSize = const Size(1440, 2800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => page),
        GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('order-${s.pathParameters['id']}')),
        GoRoute(path: '/money/quotes/:id', builder: (_, s) => Text('quote-${s.pathParameters['id']}')),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(space.customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      customerOrderRepositoryProvider.overrideWithValue(space.orders),
      customerQuoteRepositoryProvider.overrideWithValue(space.quotes),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          // the pages are read with their true words, so nothing is filmed here
          if (f != WorkspaceFeature.recordingPrivacy && (deliveries || f != WorkspaceFeature.goodsDelivery)) f,
      }),
    ],
  );
  await tester.pumpAndSettle();
}

/// Brings the control [key] into view and taps it.
Future<void> _tap(WidgetTester tester, Key key) async {
  final target = find.byKey(key).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Chooses the term [code] in the list; 'none' takes it away.
Future<void> _choose(WidgetTester tester, String code) async {
  await _tap(tester, _term);
  await _tap(tester, ValueKey('document-delivery-term-$code'));
}

/// Types [text] as the place of the term.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.descendant(of: find.byKey(_place), matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new quote with DAP Lyon keeps it, its order shows it', (tester) async {
    final space = _Space();
    final id = await space.quote();
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: id), space);
    await _choose(tester, 'DAP');
    expect(find.text(_en.handoverTermDap), findsOneWidget, reason: 'the chosen term says who carries the goods how far');
    await _type(tester, 'Lyon');
    await _tap(tester, const ValueKey('quote-save-draft'));
    final kept = await space.draft(id);
    expect(kept.header.handover.term, const DeliveryTerm(code: 'DAP', place: 'Lyon'));

    await space.quotes.send(_ws, id, revision: 1, version: kept.draftVersion);
    await _pump(tester, CustomerQuoteScreen(quoteId: id), space);
    expect(find.text(_en.handoverTermLine('DAP Lyon')), findsOneWidget);
    await space.quotes.recordDecision(
      _ws,
      id,
      QuoteDecisionInput(accepted: true, revision: 1, decidedOn: _now, source: 'email', evidence: 'mail'),
    );
    final made = await space.orders.fromQuote(_ws, id);
    await _pump(tester, CustomerOrderScreen(orderId: made.orderId), space);
    expect(find.text(_en.handoverTermLine('DAP Lyon')), findsOneWidget);
    await _pump(tester, CustomerOrderEditorScreen(orderId: made.orderId), space);
    expect(find.descendant(of: find.byKey(_place), matching: find.text('Lyon')), findsOneWidget);
  });

  testWidgets('a term without its place is not saved, and its field says so until it is filled in', (tester) async {
    final space = _Space();
    final id = await space.quote();
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: id), space);
    await _choose(tester, 'EXW');
    expect(find.text(_en.handoverTermPlaceMissing), findsNothing, reason: 'nobody had the time to type it');
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect(find.descendant(of: find.byKey(_place), matching: find.text(_en.handoverTermPlaceMissing)), findsOneWidget);
    expect((await space.draft(id)).header.handover.term, isNull);
    await _type(tester, 'Hamburg');
    expect(find.descendant(of: find.byKey(_place), matching: find.text(_en.handoverTermPlaceMissing)), findsNothing);
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect((await space.draft(id)).header.handover.term?.text, 'EXW Hamburg');
  });

  testWidgets('what the server refuses of the term is said at its field, and what was typed stays', (tester) async {
    final space = _Space();
    final id = await space.quote(const DeliveryTerm(code: 'FOB', place: 'Le Havre'));
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: id), space);
    space.quotes.refuses = DeliveryTerm.placeFact;
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect(find.descendant(of: find.byKey(_place), matching: find.text(_en.handoverTermPlaceMissing)), findsOneWidget);
    expect(find.descendant(of: find.byKey(_place), matching: find.text('Le Havre')), findsOneWidget);
    space.quotes.refuses = DeliveryTerm.codeFact;
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect(find.descendant(of: find.byKey(_term), matching: find.text(_en.handoverTermCodeRefused)), findsOneWidget);
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect((await space.draft(id)).header.handover.term?.text, 'FOB Le Havre');
  });

  testWidgets('a return order asks for no term, so one half typed before does not stop its save', (tester) async {
    final space = _Space();
    final saved = await space.orders.saveDraft(
      _ws,
      input: const OrderDraftInput(
        subjectId: 'c-1',
        lines: [_beans],
        header: CustomerOrderHeader({'delivery_mode': 'pickup'}),
      ),
    );
    await _pump(tester, CustomerOrderEditorScreen(orderId: saved.orderId), space);
    await _choose(tester, 'DAP');
    await _tap(tester, const ValueKey('order-save-draft'));
    expect(find.descendant(of: find.byKey(_place), matching: find.text(_en.handoverTermPlaceMissing)), findsOneWidget);
    await _tap(tester, const ValueKey('order-type'));
    await _tap(tester, ValueKey('order-type-${OrderType.returnOrder.wire}'));
    await _tap(tester, const ValueKey('order-save-draft'));
    expect(find.text(_en.handoverTermPlaceMissing), findsNothing);
    expect(find.textContaining(_en.orderTypeFactReturns), findsOneWidget, reason: 'the save went on to what a return asks');
  });

  testWidgets('none takes a kept term away', (tester) async {
    final space = _Space();
    final id = await space.quote(const DeliveryTerm(code: 'DAP', place: 'Lyon'));
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: id), space);
    await _choose(tester, 'none');
    expect(find.byKey(_place), findsNothing);
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect((await space.draft(id)).header.handover.term, isNull);
  });

  testWidgets('it is asked where goods are collected or delivered; a kept one is always there', (tester) async {
    final space = _Space();
    final id = await space.quote();
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: id), space);
    expect(find.byKey(_term), findsOneWidget);
    for (final (mode, shown) in [('counter', findsNothing), ('delivered', findsOneWidget), ('asIs', findsNothing)]) {
      await _tap(tester, const ValueKey('document-delivery-mode'));
      await _tap(tester, ValueKey('document-delivery-mode-$mode'));
      expect(find.byKey(_term), shown, reason: mode);
    }
    // a code of a later server, which this app does not know
    space.quotes.handover = null;
    final named = await space.quote(const DeliveryTerm(code: 'NEW', place: 'Lyon'));
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: named), space);
    await _tap(tester, const ValueKey('document-delivery-mode'));
    await _tap(tester, const ValueKey('document-delivery-mode-counter'));
    expect(find.byKey(_term), findsOneWidget, reason: 'what is kept can be seen and taken away');
    await _tap(tester, const ValueKey('quote-save-draft'));
    expect((await space.draft(named)).header.handover.term?.text, 'NEW Lyon');
    await _pump(tester, CustomerQuoteEditorScreen(quoteId: id), space, deliveries: false);
    expect(find.byKey(_term), findsNothing);
    await _pump(tester, const CustomerQuoteEditorScreen(quoteId: newQuoteId), space);
    expect(find.byKey(_term), findsOneWidget, reason: 'without a choice the goods of a new quote are delivered');
  });
}
