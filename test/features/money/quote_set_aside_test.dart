// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An accepted quote is set aside on its page: the reason, every refusal in words with its way, the unfinished invoice that
// goes only after a second yes, and what the page and the list say afterwards.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/quotes/demo_quote_set_aside.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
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
const _phone = Size(360, 800);
const _desk = Size(1440, 900);

/// Quotes of a server that cannot set one aside: it never names that.
class _OlderServer extends FakeCustomerQuoteRepository {
  _OlderServer({required super.clock});

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async {
    final q = await super.quote(workspaceId, quoteId);
    return CustomerQuote(
      id: q.id,
      subjectId: q.subjectId,
      reference: q.reference,
      status: q.status,
      expired: q.expired,
      revisions: q.revisions,
      decision: q.decision,
      invoiceId: q.invoiceId,
    );
  }
}

/// Lets what was asked arrive and the page settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [screen] over one accepted quote at [size] in double text.
Future<FakeCustomerQuoteRepository> _open(
  WidgetTester tester, {
  Widget screen = const CustomerQuoteScreen(quoteId: 'quote-1'),
  Size size = _phone,
  FakeCustomerQuoteRepository Function(DateTime Function() clock)? quotesOf,
  Set<WorkspacePermission> permissions = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
}) async {
  var now = DateTime(2026, 11, 21);
  final quotes = (quotesOf ?? (clock) => FakeCustomerQuoteRepository(clock: clock))(() => now);
  final customers = FakeBillingCustomerRepository();
  Widget page(String name, GoRouterState s) => Scaffold(body: Text('$name-${s.pathParameters['id']}'));
  await pumpApp(
    tester,
    null,
    size: size,
    textScale: 2,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
        GoRoute(path: '/money/orders/:id', builder: (_, s) => page('order', s)),
        GoRoute(path: '/invoices/:id', builder: (_, s) => page('invoice', s)),
        GoRoute(path: '/money/engagements/:id', builder: (_, s) => page('service', s)),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.invoicing,
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.customerQuotes,
        WorkspaceFeature.salesOrders,
        WorkspaceFeature.serviceFulfilment,
      }),
      myPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  final read = container.read(clockProvider).now();
  now = DateTime(read.year, read.month, read.day);
  customers.seed(
    workspaceId,
    const BillingParty(
      subjectId: 'c-1',
      revision: 1,
      capacity: 'business',
      draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
    ),
  );
  quotes
    ..seedSent(
      workspaceId,
      subjectId: 'c-1',
      lines: const [
        StandaloneLine(description: 'Work', quantity: '1.5', unitCode: 'hour', unitLabel: 'h', unitPrice: '80'),
      ],
      issuedOn: addCalendarDays(now, -5),
      validUntil: addCalendarDays(now, 25),
    )
    ..seedAccepted(workspaceId, 0, decidedOn: now);
  container
    ..invalidate(customerQuotePagesProvider)
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
  await _settle(tester);
  return quotes;
}

/// Opens the form (showQuoteSetAside) from More, as a person does.
Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('quote-more')));
  await _settle(tester);
  await tester.ensureVisible(find.byKey(const ValueKey('quote-set-aside')));
  await tester.tap(find.byKey(const ValueKey('quote-set-aside')));
  await _settle(tester);
}

/// Types [reason] and presses the form's button.
Future<void> _submit(WidgetTester tester, String reason) async {
  await tester.enterText(find.byKey(const ValueKey('quote-set-aside-reason')), reason);
  await tester.tap(find.byKey(const ValueKey('quote-set-aside-submit')));
  await _settle(tester);
}

/// The requests to set a quote aside that were sent.
Iterable<String> _sent(FakeCustomerQuoteRepository quotes) => quotes.calls.where((c) => c.startsWith('setAside'));

void main() {
  for (final (name, size) in [('a phone', _phone), ('a desk', _desk)]) {
    testWidgets('on $name an accepted quote is set aside with its reason, and offers nothing afterwards', (tester) async {
      final quotes = await _open(tester, size: size);
      expect(find.byKey(const ValueKey('quote-make-order')), findsOneWidget, reason: 'an accepted quote becomes an order');
      await _openForm(tester);
      expect(find.text(_en.quoteSetAsideIntro), findsOneWidget);
      await _submit(tester, '   ');
      expect(find.text(_en.quoteSetAsideReasonNeeded), findsOneWidget);
      expect(_sent(quotes), isEmpty, reason: 'an empty reason is not sent');
      await _submit(tester, 'The customer moved away');
      expect(_sent(quotes), ['setAside']);
      expect(find.byKey(const ValueKey('quote-set-aside-submit')), findsNothing);
      expect(find.widgetWithText(StatusChip, _en.quoteStatusSetAside), findsOneWidget);
      expect(find.widgetWithText(StatusChip, _en.quoteStatusCancelled), findsNothing);
      expect(find.byKey(const ValueKey('quote-set-aside-on')), findsOneWidget);
      expect(find.textContaining('The customer moved away'), findsOneWidget);
      for (final gone in ['quote-make-order', 'quote-convert', 'quote-ask-deposit', 'quote-set-aside', 'quote-more']) {
        expect(find.byKey(ValueKey(gone)), findsNothing, reason: gone);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('on $name each thing that stands is named, keeps what was typed and leads to its page', (tester) async {
      final quotes = await _open(tester, size: size);
      final ways = {
        QuoteKeptBy.order: 'order-x-1',
        QuoteKeptBy.invoice: 'invoice-x-1',
        QuoteKeptBy.deposit: 'invoice-x-1',
        QuoteKeptBy.service: 'service-x-1',
        QuoteKeptBy.delivery: null,
        QuoteKeptBy.partnerOrder: null,
      };
      for (final MapEntry(key: by, value: page) in ways.entries) {
        final refusal = demoQuoteKept(by, page == null ? null : 'x-1');
        await _openForm(tester);
        quotes.failNext = refusal;
        await _submit(tester, 'No longer wanted');
        expect(find.text(quoteRefusalText(_en, refusal)), findsOneWidget, reason: by.name);
        expect(find.text('No longer wanted'), findsOneWidget, reason: 'the reason stays after $by');
        final way = find.byKey(const ValueKey('quote-set-aside-way'));
        if (by == QuoteKeptBy.partnerOrder) {
          expect(way, findsNothing, reason: 'the order of the other business has no page here');
          return;
        }
        await tester.ensureVisible(way);
        await tester.tap(way);
        await _settle(tester);
        expect(find.byKey(const ValueKey('quote-set-aside-submit')), findsNothing, reason: by.name);
        if (page == null) continue;
        expect(find.text(page), findsOneWidget, reason: by.name);
        GoRouter.of(tester.element(find.text(page))).go('/');
        await _settle(tester);
      }
    });

    testWidgets('on $name an unfinished invoice goes only after a second yes', (tester) async {
      final quotes = await _open(tester, size: size);
      const draft = QuoteRefusal(QuoteRefusalKind.kept, kept: QuoteKeptBy.draft);
      await _openForm(tester);
      quotes.failNext = draft;
      await _submit(tester, 'No longer wanted');
      expect(find.text(_en.quoteSetAsideDraftBody), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('quote-set-aside-draft-no')));
      await _settle(tester);
      expect(_sent(quotes), ['setAside'], reason: 'no sends nothing more');
      expect(find.text(_en.quoteKeptByDraft), findsOneWidget);
      expect(find.text('No longer wanted'), findsOneWidget);
      quotes.failNext = draft;
      await _submit(tester, 'No longer wanted');
      await tester.tap(find.byKey(const ValueKey('quote-set-aside-draft-yes')));
      await _settle(tester);
      expect(_sent(quotes), ['setAside', 'setAside', 'setAside with drafts']);
      expect(find.widgetWithText(StatusChip, _en.quoteStatusSetAside), findsOneWidget);
    });
  }

  testWidgets('two presses send one request', (tester) async {
    final quotes = await _open(tester);
    await _openForm(tester);
    await tester.enterText(find.byKey(const ValueKey('quote-set-aside-reason')), 'Once');
    final button = find.byKey(const ValueKey('quote-set-aside-submit'));
    await tester.tap(button);
    await tester.tap(button, warnIfMissed: false);
    await _settle(tester);
    expect(_sent(quotes), hasLength(1));
  });

  testWidgets('a lost answer keeps the form with its reason, and the next press does it', (tester) async {
    final quotes = await _open(tester);
    await _openForm(tester);
    quotes.failNext = Exception('offline');
    await _submit(tester, 'No longer wanted');
    expect(find.text(_en.quoteUnreached), findsOneWidget);
    expect(find.text('No longer wanted'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quote-set-aside-submit')));
    await _settle(tester);
    expect(find.widgetWithText(StatusChip, _en.quoteStatusSetAside), findsOneWidget);
  });

  testWidgets('the list says Set aside, not Cancelled', (tester) async {
    final quotes = await _open(tester, screen: const CustomerQuotesScreen(), size: _desk);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final workspaceId = container.read(currentWorkspaceProvider).value!.id;
    await quotes.setAside(workspaceId, 'quote-1', reason: 'Gone', dropDrafts: false);
    container.invalidate(customerQuotePagesProvider);
    await _settle(tester);
    expect(find.widgetWithText(StatusChip, _en.quoteStatusSetAside), findsOneWidget);
    expect(find.text(_en.quoteStatusCancelled), findsNothing);
  });

  testWidgets('an older server is not asked', (tester) async {
    await _open(tester, quotesOf: (clock) => _OlderServer(clock: clock), size: _desk);
    await tester.tap(find.byKey(const ValueKey('quote-more')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-ask-deposit')), findsOneWidget, reason: 'the menu is open');
    expect(find.byKey(const ValueKey('quote-set-aside')), findsNothing);
  });

  testWidgets('somebody who may not issue invoices is not offered it', (tester) async {
    await _open(tester, permissions: const {WorkspacePermission.viewFinances}, size: _desk);
    expect(find.byKey(const ValueKey('quote-status')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-more')), findsNothing);
  });
}
