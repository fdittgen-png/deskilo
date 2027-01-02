// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the quote screens as an issuer uses them: the list reads as
// the seller's own with its statuses and the amounts a sent revision froze, a
// list that could not be read is not an empty one, a sent quote offers Amend and
// Cancel (a draft Send and Discard) and each is the server's decision, the
// editor saves a draft at its version and says a stale save, and a send of an
// incomplete quote names what is missing.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/date_field.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/core/ui/kit/kit_card.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart' show OrderStatus;
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

final _en = AppLocalizationsEn();
final _now = DateTime(2026, 11, 21);

const _line = StandaloneLine(
  description: 'Consulting',
  quantity: '1.5',
  unitCode: 'hour',
  unitLabel: 'h',
  unEceCode: 'HUR',
  unitPrice: '80',
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

class _Setup {
  _Setup(this.quotes, this.workspaceId, this.today);

  final FakeCustomerQuoteRepository quotes;
  final String workspaceId;

  /// The day the screen's own clock reads.
  final DateTime today;
}

/// Opens [screen] over a fake with one sent quote (QUO-0001 for Atelier Lumi,
/// 1.5 h at 80.00 net: EUR 144.00 with 20 % VAT) and one draft.
Future<_Setup> _open(
  WidgetTester tester,
  Widget screen, {
  Set<WorkspacePermission>? permissions,
  bool withQuotes = true,
  List<Override> extra = const [],
  FakeCustomerQuoteRepository Function(DateTime Function() clock)? quotesOf,
  Size size = const Size(900, 1600),
  PaymentTermProfileRepository? paymentTermProfiles,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var clockNow = _now;
  final quotes = (quotesOf ?? (clock) => FakeCustomerQuoteRepository(clock: clock))(() => clockNow);
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(path: '/money/quotes', builder: (_, _) => const Text('list-page')),
      GoRoute(path: '/money/quotes/:id', builder: (_, s) => Text('detail-${s.pathParameters['id']}')),
      GoRoute(path: '/money/quotes/:id/edit', builder: (_, s) => Text('edit-${s.pathParameters['id']}')),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('order-${s.pathParameters['id']}')),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(paymentTermProfiles: paymentTermProfiles),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      ...extra,
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(
        permissions ??
            const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
      ),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  // the screen's own clock is the day: the quotes are dated from it
  final read = container.read(clockProvider).now();
  final today = DateTime(read.year, read.month, read.day);
  clockNow = today;
  customers.seed(workspaceId, _lumi);
  if (withQuotes) {
    quotes
      ..seedSent(
        workspaceId,
        subjectId: 'c-1',
        lines: const [_line],
        issuedOn: addCalendarDays(today, -5),
        validUntil: addCalendarDays(today, 25),
      )
      ..seedDraft(
        workspaceId,
        subjectId: 'c-1',
        lines: const [_line],
        issuedOn: today,
        validUntil: addCalendarDays(today, 30),
      );
  }
  container
    ..invalidate(customerQuotePagesProvider)
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')))
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-2')));
  await _settle(tester);
  return _Setup(quotes, workspaceId, today);
}

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The due date field of the conversion sheet.
AppDateField _dueField(WidgetTester tester) =>
    tester.widget<AppDateField>(find.byKey(const ValueKey('quote-convert-due-date')));

/// The due date the conversion sheet proposes.
DateTime? _dueProposed(WidgetTester tester) => _dueField(tester).value;

/// Accepts quote-1 as the issuer records it, then opens its conversion sheet.
Future<_Setup> _openConversion(
  WidgetTester tester, {
  List<Override> extra = const [],
  PaymentTermProfileRepository? paymentTermProfiles,
  Size size = const Size(900, 1600),
}) async {
  final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'),
      extra: extra, paymentTermProfiles: paymentTermProfiles, size: size);
  await setup.quotes.recordDecision(
    setup.workspaceId,
    'quote-1',
    QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
  );
  ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
      .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('quote-convert')));
  await _settle(tester);
  return setup;
}

/// Presses [key] among the corrections behind the page's worded More.
Future<void> _more(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('quote-more')));
  await _settle(tester);
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// [key] among the page's actions: the bottom bar's on a phone, the page bar's main action at the desk (#4795).
Finder _inBar(String key) => find.descendant(
  of: find.byWidgetPredicate((w) => w is BottomActionBar || w is AppBar),
  matching: find.byKey(ValueKey(key)),
);

/// The business's day in these tests is a day no device clock shows: what a screen offers as a date must be it.
final _businessDay = DateTime(2031, 5, 17);
final _dayOverrides = [
  businessDayProvider.overrideWithValue(_businessDay),
  invoiceDueDaysProvider.overrideWithValue(21),
];

/// A server that finds the invoice of the accepted quote not issuable yet: it names what is missing by its stable keys.
class _NotIssuable extends FakeCustomerQuoteRepository {
  _NotIssuable({required super.clock});

  @override
  Future<QuoteConversionPrep> prepareConversion(
    String workspaceId,
    String quoteId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async {
    final ready = await super.prepareConversion(workspaceId, quoteId, serviceDate: serviceDate, dueOn: dueOn);
    return QuoteConversionPrep(
      draftRevision: ready.draftRevision,
      missing: const ['buyer_address', 'due_on'],
      acceptedTotalCents: ready.acceptedTotalCents,
      wouldBeTotalCents: null,
      currency: ready.currency,
      contextChanged: false,
      reviewDigest: ready.reviewDigest,
    );
  }
}

/// A server whose invoice would now come to more than what was accepted: its context moved since the acceptance.
class _Moved extends FakeCustomerQuoteRepository {
  _Moved({required super.clock});

  @override
  Future<QuoteConversionPrep> prepareConversion(
    String workspaceId,
    String quoteId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async {
    final ready = await super.prepareConversion(workspaceId, quoteId, serviceDate: serviceDate, dueOn: dueOn);
    return QuoteConversionPrep(
      draftRevision: ready.draftRevision,
      missing: const [],
      acceptedTotalCents: ready.acceptedTotalCents,
      wouldBeTotalCents: ready.acceptedTotalCents + 1000,
      currency: ready.currency,
      contextChanged: true,
      reviewDigest: 'moved',
    );
  }
}

/// A server that commits the conversion and then loses the answer, and whose next read of the quote fails too: the sheet cannot know.
class _LostAnswer extends FakeCustomerQuoteRepository {
  _LostAnswer({required super.clock});

  var _lost = false;
  var _readFails = false;

  @override
  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    final done = await super.convert(workspaceId, quoteId, draftRevision: draftRevision, requestId: requestId, reviewedDigest: reviewedDigest);
    if (_lost) return done;
    _lost = true;
    _readFails = true;
    throw Exception('the answer was lost');
  }

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async {
    if (_readFails) {
      _readFails = false;
      throw Exception('the read failed too');
    }
    return super.quote(workspaceId, quoteId);
  }
}

/// A server too slow for the first conversion: it stops and undoes everything. A read of the quote after it fails, so a
/// look for the invoice is noticed.
class _TooSlow extends FakeCustomerQuoteRepository {
  _TooSlow({required super.clock});

  /// The request ids received, in order.
  final sent = <String>[];

  @override
  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    sent.add(requestId);
    if (sent.length == 1) throw const PostgrestException(message: 'statement timeout', code: PgCode.queryCanceled);
    return super.convert(workspaceId, quoteId, draftRevision: draftRevision, requestId: requestId, reviewedDigest: reviewedDigest);
  }

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async {
    if (sent.length == 1) throw StateError('nothing was issued: there is nothing to look for');
    return super.quote(workspaceId, quoteId);
  }
}

void main() {
  // the table measures its values: in the app's font, as at a desk
  setUpAll(loadRealFonts);

  testWidgets('the list shows each quote with its reference, status and the '
      'amount its sent revision froze', (tester) async {
    await _open(tester, const CustomerQuotesScreen());
    expect(find.text(_en.quotesIntro), findsOneWidget);
    expect(find.textContaining('QUO-0001'), findsOneWidget);
    expect(find.textContaining('Atelier Lumi'), findsWidgets);
    // #4492 — a records table: the state in its chip on the row and as a
    // filter above it, the amount on the row and in the total under it.
    expect(find.widgetWithText(StatusChip, _en.quoteStatusSent), findsOneWidget);
    expect(find.widgetWithText(StatusChip, _en.invoicingStatusDraft), findsOneWidget);
    expect(find.textContaining(_en.quoteStatusSent), findsWidgets);
    // a column heading is set in capitals
    expect(find.text(_en.quoteFieldValidUntil.toUpperCase()), findsOneWidget);
    // 1.5 h at 80.00 net, 20 % VAT: EUR 144.00, worked out when it was sent
    expect(find.textContaining('144'), findsWidgets);
  });

  testWidgets('#4492 on a phone a quote is a card with the same facts; a draft '
      'is named by its number and its customer (#4996) and says its state once', (tester) async {
    await _open(tester, const CustomerQuotesScreen(), size: const Size(390, 844));
    final sent = find.byKey(const ValueKey('quote-row-quote-1'));
    final draft = find.byKey(const ValueKey('quote-row-quote-2'));
    expect(find.descendant(of: sent, matching: find.textContaining('QUO-0001')), findsOneWidget);
    expect(find.descendant(of: sent, matching: find.textContaining('144')), findsOneWidget);
    expect(find.descendant(of: draft, matching: find.text('QUO-0002 ·')), findsOneWidget);
    expect(find.descendant(of: draft, matching: find.text('Atelier Lumi')), findsOneWidget);
    // the state is its chip on the card, as on the row, and is said once
    expect(
      find.descendant(of: sent, matching: find.widgetWithText(StatusChip, _en.quoteStatusSent)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: draft, matching: find.widgetWithText(StatusChip, _en.invoicingStatusDraft)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: draft, matching: find.textContaining(_en.invoicingStatusDraft)),
      findsOneWidget,
    );
  });

  testWidgets('#4492 a row opens its quote', (tester) async {
    await _open(tester, const CustomerQuotesScreen());
    await tester.tap(find.text('QUO-0001'));
    await _settle(tester);
    expect(find.text('detail-quote-1'), findsOneWidget);
  });

  testWidgets('a list that could not be read says so and tries again; it is '
      'never an empty list', (tester) async {
    final setup = await _open(tester, const CustomerQuotesScreen(), withQuotes: false);
    expect(find.byKey(const ValueKey('quotes-empty')), findsOneWidget);
    setup.quotes.failNext = Exception('offline');
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .invalidate(customerQuotePagesProvider);
    await _settle(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.byKey(const ValueKey('quotes-empty')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('quotes-retry')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quotes-empty')), findsOneWidget);
  });

  testWidgets('a person without the right to issue reads the quotes and finds '
      'no New quote', (tester) async {
    await _open(
      tester,
      const CustomerQuotesScreen(),
      permissions: const {WorkspacePermission.viewFinances},
    );
    expect(find.textContaining('QUO-0001'), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-new')), findsNothing);
  });

  testWidgets('a sent quote shows what was frozen, never changes in place, and '
      'offers Amend and Cancel', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    // #4492 — the page's name is in its bar, the quote's number in it
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text(_en.quotePageTitle('QUO-0001')),
      ),
      findsOneWidget,
    );
    // the state is a word on its tone, as in the list, in the summary card
    // with the customer and the amount
    final summary = find.byKey(const ValueKey('quote-summary'));
    expect(find.descendant(of: summary, matching: find.byType(KitCard), matchRoot: true), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.byKey(const ValueKey('quote-customer'))), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.byKey(const ValueKey('quote-total'))), findsOneWidget);
    final state = find.byKey(const ValueKey('quote-status'));
    expect(find.widgetWithText(StatusChip, _en.quoteStatusSent), findsOneWidget);
    expect(find.descendant(of: state, matching: find.text(_en.quoteStatusSent)), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('quote-customer')), matching: find.text('Atelier Lumi'), matchRoot: true),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('quote-total')), findsOneWidget);
    // 120.00 net and 24.00 of VAT make the 144.00
    final vat = find.byKey(const ValueKey('document-vat'));
    expect(find.descendant(of: vat, matching: find.textContaining('120.00')), findsOneWidget);
    expect(find.descendant(of: vat, matching: find.textContaining('24.00')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-sent-as')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-edit')), findsNothing);
    // the action of the moment is in the bottom bar; the corrections are
    // behind More, not beside it
    expect(_inBar('quote-record-answer'), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-amend')), findsNothing);
    await _more(tester, 'quote-amend');
    // the amendment is another revision, a draft, opened in the editor
    expect(setup.quotes.calls, contains('amend'));
    expect(find.text('edit-quote-1'), findsOneWidget);
  });

  testWidgets('a sent quote is cancelled by the issuer; a refusal is said and '
      'nothing changes', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    setup.quotes.mayIssue = () => false;
    await _more(tester, 'quote-cancel');
    expect(find.text(_en.quoteNotAllowedAction), findsOneWidget);
    expect(find.textContaining(_en.quoteStatusSent), findsWidgets);
    setup.quotes.mayIssue = () => true;
    await _more(tester, 'quote-cancel');
    expect(find.textContaining(_en.quoteStatusCancelled), findsWidgets);
  });

  testWidgets('a draft is sent from its page and keeps the number it was created '
      'with (#4996); an incomplete one names what is missing', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-2'));
    expect(find.byKey(const ValueKey('quote-amounts-on-send')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-total')), findsNothing);
    // #4996 — a draft has its number: the bar names it, and "Draft" is
    // said once, in its chip
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text(_en.quotePageTitle('QUO-0002'))),
      findsOneWidget,
    );
    expect(find.text(_en.invoicingStatusDraft), findsOneWidget);
    expect(find.widgetWithText(StatusChip, _en.invoicingStatusDraft), findsOneWidget);
    await tester.tap(_inBar('quote-send'));
    await _settle(tester);
    // #4817 -- the page sends the draft as last saved, and says so with the lines that go out
    expect(find.byKey(const ValueKey('quote-send-question')), findsOneWidget);
    expect(find.text(_en.quoteSendSavedTitle), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quote-send-confirm')));
    await _settle(tester);
    expect(find.text(_en.quotePageTitle('QUO-0002')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-total')), findsOneWidget);
    expect(setup.quotes.calls, contains('send'));
  });

  for (final (label, screen, send) in [
    ('its page', const CustomerQuoteScreen(quoteId: 'quote-2'), 'quote-send'),
    ('the editor', const CustomerQuoteEditorScreen(quoteId: 'quote-2'), 'quote-send-now'),
  ]) {
    testWidgets("a quote refused for the business's address offers the sheet on $label, and is sent afterwards", (tester) async {
      final setup = await _open(
        tester,
        screen,
        permissions: const {WorkspacePermission.issueInvoices, WorkspacePermission.workspaceSettings},
      );
      Future<void> sendIt({QuoteRefusal? refused}) async {
        await tester.tap(find.byKey(ValueKey(send)).last);
        await _settle(tester);
        // the page asks before it sends the draft as last saved; the editor saves and sends in one go
        final confirm = find.byKey(const ValueKey('quote-send-confirm'));
        if (confirm.evaluate().isNotEmpty) {
          setup.quotes.failNext = refused;
          await tester.tap(confirm);
        }
        await _settle(tester);
      }

      if (send == 'quote-send-now') {
        setup.quotes.failNext = const QuoteRefusal(QuoteRefusalKind.incomplete, missing: ['seller_address']);
      }
      await sendIt(refused: const QuoteRefusal(QuoteRefusalKind.incomplete, missing: ['seller_address']));
      expect(find.textContaining(_en.invoiceMissingSellerAddress), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('seller-facts-open')));
      await _settle(tester);
      await tester.enterText(find.byKey(const ValueKey('legal-identity-street')), '4 rue des Lilas');
      await tester.enterText(find.byKey(const ValueKey('legal-identity-postal-code')), '34120');
      await tester.enterText(find.byKey(const ValueKey('legal-identity-city')), 'Pézenas');
      final outside = find.byKey(const ValueKey('seller-facts-regime-not_subject'));
      await tester.ensureVisible(outside);
      await tester.tap(outside);
      await _settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('seller-facts-save')));
      await tester.tap(find.byKey(const ValueKey('seller-facts-save')));
      await _settle(tester);
      expect(find.text(_en.sellerFactsTitle), findsNothing);
      expect(find.byKey(const ValueKey('quote-said')), findsNothing, reason: 'the refusal no longer holds');
      await sendIt();
      expect(setup.quotes.calls.where((call) => call == 'send'), isNotEmpty);
    });
  }

  testWidgets('a person who may not change the business reads who can enter its address', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-2'));
    await tester.tap(_inBar('quote-send'));
    await _settle(tester);
    setup.quotes.failNext = const QuoteRefusal(QuoteRefusalKind.incomplete, missing: ['seller_address']);
    await tester.tap(find.byKey(const ValueKey('quote-send-confirm')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('seller-facts-note')), findsOneWidget);
    expect(find.byKey(const ValueKey('seller-facts-open')), findsNothing);
  });

  testWidgets('#4492 a first draft is discarded from More, and the page leaves '
      'for the list', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-2'));
    expect(find.byKey(const ValueKey('quote-discard')), findsNothing);
    await _more(tester, 'quote-discard');
    expect(setup.quotes.calls, contains('discardDraft'));
    expect(find.text('list-page'), findsOneWidget);
  });

  testWidgets('#4492 a person without the right to issue reads the quote and '
      'is offered no action and no More', (tester) async {
    await _open(
      tester,
      const CustomerQuoteScreen(quoteId: 'quote-1'),
      permissions: const {WorkspacePermission.viewFinances},
    );
    expect(find.byKey(const ValueKey('quote-summary')), findsOneWidget);
    expect(find.byType(BottomActionBar), findsNothing);
    expect(find.byKey(const ValueKey('quote-more')), findsNothing);
  });

  testWidgets('#4492 a quote that could not be read again offers nothing on '
      'the answer of before', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    expect(_inBar('quote-record-answer'), findsOneWidget);
    setup.quotes.failNext = Exception('offline');
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.byType(BottomActionBar), findsNothing);
    expect(find.byKey(const ValueKey('quote-more')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('quote-retry')));
    await _settle(tester);
    expect(_inBar('quote-record-answer'), findsOneWidget);
  });

  testWidgets('#4996 the editor numbers the lines, moves one up, renumbers and refuses a taken number', (tester) async {
    await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'new'));
    // what each line's number field and description show
    Finder shows(String key, String text) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(text));
    expect(shows('quote-line-0-no', '0010'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('quote-add-line')));
    await tester.tap(find.byKey(const ValueKey('quote-add-line')));
    await _settle(tester);
    expect(shows('quote-line-1-no', '0020'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('standalone-line-1-description')), 'Second');
    await tester.ensureVisible(find.byKey(const ValueKey('quote-line-1-up')));
    await tester.tap(find.byKey(const ValueKey('quote-line-1-up')));
    await _settle(tester);
    // moved to the top: half of the first number, the other line keeps its own
    expect(shows('quote-line-0-no', '0005'), findsOneWidget);
    expect(shows('quote-line-1-no', '0010'), findsOneWidget);
    expect(shows('standalone-line-0-description', 'Second'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('quote-renumber')));
    await tester.tap(find.byKey(const ValueKey('quote-renumber')));
    await _settle(tester);
    expect(shows('quote-line-0-no', '0010'), findsOneWidget);
    expect(shows('quote-line-1-no', '0020'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('quote-line-1-no')), '010');
    await _settle(tester);
    expect(find.text(_en.lineNumberTaken), findsWidgets);
  });

  testWidgets('#4492 the editor keeps Save draft and Send in its bottom bar', (tester) async {
    await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'quote-2'));
    expect(_inBar('quote-save-draft'), findsOneWidget);
    expect(_inBar('quote-send-now'), findsOneWidget);
  });

  testWidgets('the editor saves a draft, then says a stale save and keeps '
      'what was typed', (tester) async {
    final setup = await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'quote-2'));
    await tester.enterText(find.byKey(const ValueKey('quote-notes')), 'Thanks');
    await tester.tap(find.byKey(const ValueKey('quote-save-draft')));
    await _settle(tester);
    expect(find.text(_en.quoteDraftSaved), findsOneWidget);
    // another editor saved meanwhile: this save names a version that moved
    final quote = await setup.quotes.quote(setup.workspaceId, 'quote-2');
    await setup.quotes.saveDraft(
      setup.workspaceId,
      quoteId: 'quote-2',
      expectedVersion: quote.draft!.draftVersion,
      input: const QuoteDraftInput(subjectId: 'c-1', lines: [_line], notes: 'elsewhere'),
    );
    await tester.enterText(find.byKey(const ValueKey('quote-notes')), 'Thanks again');
    await tester.tap(find.byKey(const ValueKey('quote-save-draft')));
    await _settle(tester);
    expect(find.text(_en.quoteStale), findsOneWidget);
    expect(
      tester.widget<TextField>(find.descendant(
        of: find.byKey(const ValueKey('quote-notes')),
        matching: find.byType(TextField),
      )).controller!.text,
      'Thanks again',
    );
  });

  testWidgets('a new quote needs a customer, is saved as a draft and sent; the '
      'server names what an incomplete quote lacks', (tester) async {
    final setup = await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'new'));
    await tester.tap(find.byKey(const ValueKey('quote-customer')));
    await _settle(tester);
    await tester.tap(find.text('Atelier Lumi').last);
    await _settle(tester);
    // no line typed yet: the send is refused and says what is missing
    await tester.tap(find.byKey(const ValueKey('quote-send-now')));
    await _settle(tester);
    // #5002 -- worded, never the identifier
    expect(find.textContaining('Still missing in line 1: Enter a text'), findsOneWidget);
    expect(find.textContaining('line_1'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-description')), 'Training');
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-quantity')), '2');
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-price')), '100');
    await tester.tap(find.byKey(const ValueKey('quote-send-now')));
    await _settle(tester);
    expect(find.textContaining('detail-'), findsOneWidget);
    final all = await setup.quotes.quotes(setup.workspaceId);
    expect(all.where((q) => q.status == QuoteStatus.sent).length, 2);
  });

  testWidgets('the issuer records the customer\'s answer, said as the issuer\'s '
      'own record; an acceptance after the validity is refused', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    await tester.tap(find.byKey(const ValueKey('quote-record-answer')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-decision-note')), findsOneWidget);
    expect(find.textContaining('not the customer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quote-decision-submit')));
    await _settle(tester);
    await _settle(tester);
    expect(setup.quotes.calls, contains('recordDecision'));
    expect(find.textContaining(_en.quoteStatusAccepted), findsWidgets);
    expect(find.byKey(const ValueKey('quote-decision')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-convert')), findsOneWidget);
  });

  testWidgets('an accepted quote is checked and invoiced once: the preview '
      'sets the invoice against what was accepted, and the same quote answers '
      'the same invoice', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    await setup.quotes.recordDecision(
      setup.workspaceId,
      'quote-1',
      QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
    );
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-convert')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-convert-issue')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('quote-convert-check')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-convert-accepted')), findsOneWidget);
    expect(find.textContaining('144'), findsWidgets);
    expect(find.byKey(const ValueKey('quote-convert-document')), findsOneWidget, reason: 'the accepted lines, their tax and the total');
    await tester.tap(find.byKey(const ValueKey('quote-convert-issue')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-convert-done')), findsOneWidget);
    // a second conversion of the same quote answers the same invoice
    final again = await setup.quotes.convert(
      setup.workspaceId,
      'quote-1',
      draftRevision: 1,
      requestId: 'another-request',
    );
    expect(again.replayed, isTrue);
    expect(again.invoiceId, 'demo-quote-invoice-quote-1');
  });

  testWidgets('a lost answer to the conversion is looked up in the quote, '
      'never issued twice', (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    await setup.quotes.recordDecision(
      setup.workspaceId,
      'quote-1',
      QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
    );
    // the invoice was made, then the answer was lost
    await setup.quotes.convert(setup.workspaceId, 'quote-1', draftRevision: 1, requestId: 'r1');
    setup.quotes.failNext = Exception('offline');
    final outcome = await ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .read(customerQuoteCommandProvider)
        .convert(setup.workspaceId, 'quote-1', draftRevision: 1, requestId: 'r1');
    expect(outcome, isA<CommandDone<QuoteConverted>>());
    expect((outcome as CommandDone<QuoteConverted>).value.replayed, isTrue);
    // the number is the server's to say: a found invoice names none rather than an empty one
    expect(outcome.value.number, isNull);
  });

  testWidgets('the editor offers the business\'s day as the issue date, not the device\'s', (tester) async {
    await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'new'), extra: _dayOverrides);
    expect(tester.widget<AppDateField>(find.byKey(const ValueKey('quote-issued-on'))).value, _businessDay);
  });

  testWidgets('the answer a linked customer gave itself is not said to be the issuer\'s record', (tester) async {
    final json = {
      'quote_id': 'quote-1',
      'subject_id': 'subject-1',
      'reference': 'QUO-0001',
      'status': 'accepted',
      'expired': false,
      'revisions': <Object?>[],
      'decision': {
        'decision': 'accepted',
        'revision': 1,
        'decided_on': '2026-12-01',
        'source': 'linked_business',
        'evidence': '',
        'recorded_by_issuer': false,
      },
    };
    await _open(
      tester,
      const CustomerQuoteScreen(quoteId: 'quote-1'),
      extra: [customerQuoteProvider.overrideWith((ref, key) async => CustomerQuote.fromJson(json))],
    );
    expect(find.textContaining('Accepted by the linked business in its own DesKilo, on '), findsOneWidget);
    expect(find.textContaining(_en.quoteSourceOther), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the answer sheet offers the business\'s day as the decision date', (tester) async {
    await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'), extra: _dayOverrides);
    await tester.tap(find.byKey(const ValueKey('quote-record-answer')));
    await _settle(tester);
    expect(tester.widget<AppDateField>(find.byKey(const ValueKey('quote-decided-on'))).value, _businessDay);
  });

  testWidgets('the conversion sheet offers the business\'s day as the service date and the payment term after it', (tester) async {
    await _openConversion(tester, extra: _dayOverrides);
    expect(tester.widget<AppDateField>(find.byKey(const ValueKey('quote-convert-service-date'))).value, _businessDay);
    expect(_dueProposed(tester), addCalendarDays(_businessDay, 21));
  });

  for (final (size, frame) in const [
    (Size(390, 844), 'task-sheet'),
    (Size(768, 1024), 'task-dialog'),
    (Size(1440, 900), 'task-side-panel'),
  ]) {
    testWidgets('an accepted quote is invoiced in a $frame at ${size.width.toInt()} px, left untouched without a question',
        (tester) async {
      await _openConversion(tester, size: size);
      // the frame of showInvoiceFromDocument, which an order opens too
      expect(find.byKey(ValueKey(frame)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('sheet-close')));
      await _settle(tester);
      expect(find.byKey(ValueKey(frame)), findsNothing);
    });
  }

  testWidgets('a date set for the invoice is asked about before the form is left, and no longer once it is issued', (tester) async {
    await _openConversion(tester);
    final due = find.descendant(of: find.byKey(const ValueKey('quote-convert-due-date')), matching: find.byType(EditableText));
    await tester.showKeyboard(due);
    await tester.enterText(due, '24/12/2026');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('sheet-close')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-convert-check')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-convert-issue')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('quote-convert-done')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sheet-close')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('quote-convert-done')), findsNothing);
  });

  testWidgets('#4405 what the server finds missing is worded, never shown as its raw keys, and no total is invented', (tester) async {
    final setup = await _open(
      tester,
      const CustomerQuoteScreen(quoteId: 'quote-1'),
      quotesOf: (clock) => _NotIssuable(clock: clock),
    );
    await setup.quotes.recordDecision(
      setup.workspaceId,
      'quote-1',
      QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
    );
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-convert')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('quote-convert-check')));
    await _settle(tester);
    final said = tester.widget<Text>(find.byKey(const ValueKey('quote-convert-missing'))).data!;
    expect(said, contains(_en.standaloneFactDueDate));
    expect(said, isNot(contains('due_on')));
    expect(said, contains(_en.invoiceMissingBuyerAddress));
    expect(said, isNot(contains('buyer_address')));
    expect(find.byKey(const ValueKey('quote-convert-would-be')), findsNothing);
  });

  for (final (label, size) in [('390 wide', const Size(390, 900)), ('1440 wide', const Size(1440, 900))]) {
    testWidgets('#4405 a total that moved since the acceptance names both totals and never shows the accepted lines under the new one ($label)', (tester) async {
      final setup = await _open(
        tester,
        const CustomerQuoteScreen(quoteId: 'quote-1'),
        quotesOf: (clock) => _Moved(clock: clock),
        size: size,
      );
      await setup.quotes.recordDecision(
        setup.workspaceId,
        'quote-1',
        QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('quote-convert')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('quote-convert-check')));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('quote-convert-accepted')), findsOneWidget);
      expect(find.byKey(const ValueKey('quote-convert-would-be')), findsOneWidget);
      expect(find.byKey(const ValueKey('quote-convert-differs')), findsOneWidget);
      expect(find.byKey(const ValueKey('quote-convert-document')), findsNothing, reason: 'the accepted lines do not add up to the new total');
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('quote-convert-issue'))).onPressed, isNull, reason: 'a review comes first');
    });
  }

  for (final (label, size) in [('390 wide', const Size(390, 900)), ('1440 wide', const Size(1440, 900))]) {
    testWidgets('#4405 an answer that did not come is looked for again in the quote, never guessed, and the invoice is found ($label)', (tester) async {
      final setup = await _open(
        tester,
        const CustomerQuoteScreen(quoteId: 'quote-1'),
        quotesOf: (clock) => _LostAnswer(clock: clock),
        size: size,
      );
      await setup.quotes.recordDecision(
        setup.workspaceId,
        'quote-1',
        QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('quote-convert')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('quote-convert-check')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('quote-convert-issue')));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('quote-convert-unknown')), findsOneWidget, reason: 'the answer is not known: it is said so');
      expect(find.byKey(const ValueKey('quote-convert-done')), findsNothing);
      // nothing else is offered while it is unknown: pressing the check changes nothing
      await tester.tap(find.byKey(const ValueKey('quote-convert-check')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('quote-convert-unknown')), findsOneWidget);
      expect(find.byKey(const ValueKey('quote-convert-done')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('quote-convert-look')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('quote-convert-done')), findsOneWidget, reason: 'the quote records its invoice');
      expect(find.byKey(const ValueKey('quote-convert-unknown')), findsNothing);
    });
  }

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('${width.toInt()} wide: a server too slow to invoice the quote is said, and Issue sends the same request again', (tester) async {
      late _TooSlow quotes;
      final setup = await _open(
        tester,
        const CustomerQuoteScreen(quoteId: 'quote-1'),
        quotesOf: (clock) => quotes = _TooSlow(clock: clock),
        size: Size(width, 900),
      );
      await setup.quotes.recordDecision(
        setup.workspaceId,
        'quote-1',
        QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
      await _settle(tester);
      for (final step in ['quote-convert', 'quote-convert-check', 'quote-convert-issue']) {
        await tester.tap(find.byKey(ValueKey(step)));
        await _settle(tester);
      }
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('quote-convert-unknown')), findsNothing);
      expect(find.text('The server was too slow and stopped. Nothing was saved. Try again.'), findsOneWidget);
      expect(quotes.sent, hasLength(1));
      await tester.ensureVisible(find.byKey(const ValueKey('quote-convert-issue')));
      await tester.tap(find.byKey(const ValueKey('quote-convert-issue')));
      await _settle(tester);
      expect(quotes.sent, hasLength(2));
      expect(quotes.sent.last, quotes.sent.first);
      expect(find.byKey(const ValueKey('quote-convert-done')), findsOneWidget);
    });
  }

  group('#4623 SO2 an accepted quote becomes an order', () {
    /// The quote page over linked quotes and orders, quote-1 accepted; the orders on when [ordersOn].
    Future<(_Setup, FakeCustomerOrderRepository)> openAccepted(WidgetTester tester, {bool ordersOn = true}) async {
      final orders = FakeCustomerOrderRepository(clock: () => _now);
      final setup = await _open(
        tester,
        const CustomerQuoteScreen(quoteId: 'quote-1'),
        // on a phone every action of the moment stands in the bottom bar
        size: const Size(390, 1600),
        quotesOf: (clock) {
          final quotes = FakeCustomerQuoteRepository(clock: clock);
          orders.quoteOf = quotes.forOrder;
          quotes.orderOf = orders.orderOfQuote;
          return quotes;
        },
        extra: [
          customerOrderRepositoryProvider.overrideWithValue(orders),
          enabledFeaturesSyncProvider.overrideWithValue({
            WorkspaceFeature.standaloneInvoicing,
            WorkspaceFeature.billingCustomers,
            WorkspaceFeature.customerQuotes,
            if (ordersOn) WorkspaceFeature.salesOrders,
          }),
        ],
      );
      await setup.quotes.recordDecision(
        setup.workspaceId,
        'quote-1',
        QuoteDecisionInput(accepted: true, revision: 1, decidedOn: setup.today, source: 'email'),
      );
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
      await _settle(tester);
      return (setup, orders);
    }

    testWidgets('Create the order makes one draft order with the quote\'s lines and opens it; '
        'asking again answers the same order', (tester) async {
      final (setup, orders) = await openAccepted(tester);
      expect(_inBar('quote-make-order'), findsOneWidget);
      expect(_inBar('quote-convert'), findsOneWidget, reason: 'until an order exists the quote may still be invoiced');
      await tester.tap(_inBar('quote-make-order'));
      await _settle(tester);
      expect(orders.calls, contains('fromQuote'));
      final made = (await orders.orders(setup.workspaceId)).orders.single;
      expect(find.text('order-${made.id}'), findsOneWidget, reason: 'the new order opens');
      expect(made.status, OrderStatus.draft);
      expect(made.originQuoteId, 'quote-1');
      expect(made.subjectId, 'c-1');
      expect(made.draft!.lines.single.description, _line.description);
      expect(made.draft!.lines.single.lineId, isNotNull, reason: 'the accepted lines keep their identities');
      final again = await orders.fromQuote(setup.workspaceId, 'quote-1');
      expect((again.orderId, again.replayed), (made.id, true));
      expect((await orders.orders(setup.workspaceId)).orders, hasLength(1));
    });

    testWidgets('a quote with an order opens it and is no longer invoiced beside it', (tester) async {
      final (setup, orders) = await openAccepted(tester);
      final made = await orders.fromQuote(setup.workspaceId, 'quote-1');
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')));
      await _settle(tester);
      expect(_inBar('quote-open-order'), findsOneWidget);
      expect(_inBar('quote-make-order'), findsNothing);
      expect(_inBar('quote-convert'), findsNothing);
      await expectLater(
        setup.quotes.prepareConversion(setup.workspaceId, 'quote-1', serviceDate: setup.today, dueOn: setup.today),
        throwsA(isA<QuoteRefusal>()),
      );
      await tester.tap(_inBar('quote-open-order'));
      await _settle(tester);
      expect(find.text('order-${made.orderId}'), findsOneWidget);
    });

    testWidgets('a lost answer is said, and asking again makes the order once', (tester) async {
      final (setup, orders) = await openAccepted(tester);
      orders.failNext = StateError('offline');
      await tester.tap(_inBar('quote-make-order'));
      await _settle(tester);
      expect(find.text(_en.orderUnreached), findsOneWidget);
      expect((await orders.orders(setup.workspaceId)).orders, isEmpty);
      await tester.tap(_inBar('quote-make-order'));
      await _settle(tester);
      expect((await orders.orders(setup.workspaceId)).orders, hasLength(1));
    });

    testWidgets('with the orders off an accepted quote offers no order and is invoiced as today', (tester) async {
      await openAccepted(tester, ordersOn: false);
      expect(_inBar('quote-make-order'), findsNothing);
      expect(_inBar('quote-convert'), findsOneWidget);
    });
  });

  group('#4712 a quote names its own payment terms', () {
    // the business keeps the starter profiles: Net 30 (its default) and 45 days end of month
    final profiles = [paymentTermProfilesOnProvider.overrideWithValue(true)];

    testWidgets("the draft follows the customer's terms until another profile is named, and keeps the one named", (tester) async {
      final setup = await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'quote-2'), extra: profiles, paymentTermProfiles: _StarterProfiles());
      final field = find.byKey(const ValueKey('quote-terms'));
      expect(field, findsOneWidget);
      expect(find.text(_en.documentTermsCustomer), findsOneWidget, reason: "none named: the customer's own");
      await tester.tap(field);
      await _settle(tester);
      await tester.tap(find.text('45 days end of month').last);
      await _settle(tester);
      expect(find.textContaining('45'), findsWidgets, reason: 'what the named profile says, under the field');
      await tester.tap(find.byKey(const ValueKey('quote-save-draft')));
      await _settle(tester);
      expect(find.text(_en.quoteDraftSaved), findsOneWidget);
      final saved = await setup.quotes.quote(setup.workspaceId, 'quote-2');
      expect(saved.draft!.paymentTermProfileId, '${setup.workspaceId}-terms-45eom');
    });

    testWidgets('while the business keeps no profiles there is no field, and a save names nothing', (tester) async {
      final setup = await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'quote-2'));
      expect(find.byKey(const ValueKey('quote-terms')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('quote-save-draft')));
      await _settle(tester);
      final saved = await setup.quotes.quote(setup.workspaceId, 'quote-2');
      expect(saved.draft!.paymentTermProfileId, isNull);
    });

    testWidgets("#4862 the conversion sheet proposes the due date after the business's default terms, not the reminder delay", (tester) async {
      await _openConversion(tester, extra: [..._dayOverrides, ...profiles], paymentTermProfiles: _StarterProfiles());
      expect(_dueProposed(tester), addCalendarDays(_businessDay, 30),
          reason: 'Net 30 is the default profile; the 21 days of the first reminder are not a payment term');
    });

    testWidgets("#4862 a customer with terms of its own is proposed the due date they give", (tester) async {
      await _openConversion(tester, extra: [..._dayOverrides, ...profiles], paymentTermProfiles: _CustomerOwnProfile());
      expect(_dueProposed(tester), paymentTermDueOn(_businessDay, 45, endOfMonth: true));
    });

    testWidgets('#4862 a due date the issuer set stays theirs when the terms arrive', (tester) async {
      final slow = _SlowProfiles();
      await _openConversion(tester, extra: [..._dayOverrides, ...profiles], paymentTermProfiles: slow);
      expect(_dueProposed(tester), addCalendarDays(_businessDay, 21), reason: 'before the profiles are read: the registered term');
      _dueField(tester).onChanged((date: DateTime(2031, 6, 2), problem: null));
      await _settle(tester);
      slow.release();
      await _settle(tester);
      expect(_dueProposed(tester), DateTime(2031, 6, 2));
    });

    testWidgets('an amendment starts from the terms the sent revision named', (tester) async {
      final setup = await _open(tester, const CustomerQuoteEditorScreen(quoteId: 'quote-2'), extra: profiles, paymentTermProfiles: _StarterProfiles());
      final quotes = setup.quotes;
      final draft = (await quotes.quote(setup.workspaceId, 'quote-2')).draft!;
      await quotes.saveDraft(
        setup.workspaceId,
        quoteId: 'quote-2',
        expectedVersion: draft.draftVersion,
        input: QuoteDraftInput(subjectId: 'c-1', lines: const [_line], terms: DocumentTerms('${setup.workspaceId}-terms-45eom')),
      );
      final named = (await quotes.quote(setup.workspaceId, 'quote-2')).draft!;
      await quotes.send(setup.workspaceId, 'quote-2', revision: named.revision, version: named.draftVersion);
      await quotes.amend(setup.workspaceId, 'quote-2');
      expect((await quotes.quote(setup.workspaceId, 'quote-2')).draft!.paymentTermProfileId, '${setup.workspaceId}-terms-45eom');
    });
  });
}

/// The Demo's starter profiles, kept by whichever business the test opens.
class _StarterProfiles extends InMemoryPaymentTermProfiles {
  @override
  Future<List<PaymentTermProfile>> profiles(String workspaceId) =>
      InMemoryPaymentTermProfiles.starter(workspaceId).profiles(workspaceId);
}

/// #4862 -- the starter profiles, and a customer who names 45 days end of month as its own.
class _CustomerOwnProfile extends _StarterProfiles {
  @override
  Future<String?> memberProfileId(String workspaceId, String memberId) async => '$workspaceId-terms-45eom';
}

/// #4862 -- the starter profiles, read only once the test releases them.
class _SlowProfiles extends _StarterProfiles {
  final _released = Completer<void>();

  void release() => _released.complete();

  @override
  Future<List<PaymentTermProfile>> profiles(String workspaceId) async {
    await _released.future;
    return super.profiles(workspaceId);
  }
}
