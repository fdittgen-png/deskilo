// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asking a deposit on an accepted quote from its page, on a phone and at the desk, with larger text: a share, an amount,
// what may not be asked, a country without a deposit invoice, and a person without the right.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessNoVatProvider;
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The deposit commands as the server answers them, or [refusal] in their place; it keeps what was asked.
class _Deposits implements QuoteDepositPort {
  _Deposits({this.refusal});

  final QuoteDepositRefusal? refusal;
  final asked = <DepositAsk>[];
  final issued = <int>[];

  @override
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) async {
    asked.add(ask);
    if (refusal case final refusal?) Error.throwWithStackTrace(refusal, StackTrace.current);
    final cents = switch (ask) {
      DepositShare(:final percent) => (14400 * percent / 100).round(),
      DepositAmount(:final cents) => cents,
    };
    final net = (cents / 1.2).round();
    return QuoteConversionPrep.fromDepositJson({
      'draft_revision': asked.length,
      'amount_minor': cents,
      'context_changed': false,
      'review_digest': '',
      'preview': {
        'missing': const <String>[],
        'preview': {
          'total_cents': cents,
          'currency': 'EUR',
          'lines': [
            {
              'kind': 'service',
              'label': 'Deposit: quote QUO-0001',
              'supply': 'general',
              'quantity': 1,
              'vat_percent': 20,
              'vat_category': 'S',
              'amount_cents': cents,
              'commercial': {
                'unit': const {'code': 'piece', 'label': 'pc', 'un_ece_code': 'H87'},
                'supply': 'general',
                'amounts': {
                  'rule': 'half_up_per_line',
                  'currency': 'EUR',
                  'net_minor': '$net',
                  'tax_minor': '${cents - net}',
                  'gross_minor': '$cents',
                },
                'line_id': '6f1b2c3d-0000-4000-8000-000000000002',
                'version': 1,
                'quantity': '1',
                'tax_facts': const {'category': 'S', 'tax_point': '2026-12-20', 'vat_percent': 20},
                'unit_price': {'basis': 'gross', 'amount': '${cents / 100}', 'currency': 'EUR', 'base_quantity': '1'},
              },
            },
          ],
          'vat_totals': [
            {'percent': 20, 'category': 'S', 'net_cents': net, 'vat_cents': cents - net, 'gross_cents': cents},
          ],
        },
      },
    });
  }

  @override
  Future<QuoteConverted> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    issued.add(draftRevision);
    return const QuoteConverted(invoiceId: 'i-1', number: 'INV-0007', replayed: false);
  }
}

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the page of an accepted quote over EUR 144.00 at [width] with text a third larger, for a person with [permissions].
Future<void> _openAccepted(
  WidgetTester tester,
  _Deposits deposits, {
  required double width,
  Set<WorkspacePermission> permissions = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
  bool standaloneOn = true,
  bool chargesVat = true,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final quotes = FakeCustomerQuoteRepository(clock: () => DateTime(2026, 11, 21));
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    const CustomerQuoteScreen(quoteId: 'quote-1'),
    overrides: [
      ...standardTestOverrides(),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      quoteDepositPortProvider.overrideWithValue(deposits),
      businessNoVatProvider.overrideWithValue(chargesVat ? null : (exempt: true, wording: '')),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(permissions),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.customerQuotes,
        if (standaloneOn) WorkspaceFeature.standaloneInvoicing,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  final now = container.read(clockProvider).now();
  final today = DateTime(now.year, now.month, now.day);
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
      lines: const [StandaloneLine(lineId: 'l-1', description: 'Consulting', quantity: '1.5', unitCode: 'hour', unitLabel: 'hours', unitPrice: '80')],
      issuedOn: addCalendarDays(today, -5),
      validUntil: addCalendarDays(today, 25),
    )
    ..seedAccepted(workspaceId, 0, decidedOn: today);
  container.invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
  await _settle(tester);
}

/// Taps [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await _settle(tester);
  await tester.tap(target);
  await _settle(tester);
}

/// Opens the deposit form from the quote's More.
Future<void> _ask(WidgetTester tester) async {
  await _tap(tester, 'quote-more');
  await _tap(tester, 'quote-ask-deposit');
}

/// Looks behind More, where there is one: no deposit can be asked.
Future<void> _expectNotOffered(WidgetTester tester) async {
  if (find.byKey(const ValueKey('quote-more')).evaluate().isNotEmpty) await _tap(tester, 'quote-more');
  expect(find.byKey(const ValueKey('quote-ask-deposit')), findsNothing);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('a deposit of 30 % is proposed, checked with its VAT and issued ($width)', (tester) async {
      final deposits = _Deposits();
      await _openAccepted(tester, deposits, width: width);
      await _ask(tester);
      expect(find.text(_en.standaloneInvoiceServiceDate), findsNothing, reason: 'a deposit has no service date');
      await _tap(tester, 'quote-deposit-check');
      expect((deposits.asked.single as DepositShare).percent, 30);
      final card = find.byKey(const ValueKey('quote-deposit-document'));
      for (final amount in ['36.00', '7.20', '43.20']) {
        expect(find.descendant(of: card, matching: find.textContaining(amount)), findsWidgets, reason: amount);
      }
      await _tap(tester, 'quote-deposit-issue');
      expect(deposits.issued, [1]);
      expect(find.text(_en.quoteConvertDone('INV-0007')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the sheet speaks of VAT only where the business charges it ($width)', (tester) async {
      for (final chargesVat in [true, false]) {
        await _openAccepted(tester, _Deposits(), width: width, chargesVat: chargesVat);
        await _ask(tester);
        await _tap(tester, 'quote-deposit-by-amount');
        expect(find.text(_en.quoteDepositIntro), chargesVat ? findsOneWidget : findsNothing);
        expect(find.textContaining(_en.quoteDepositAmount), chargesVat ? findsWidgets : findsNothing);
        expect(find.text(_en.quoteDepositIntroNoVat), chargesVat ? findsNothing : findsOneWidget);
        expect(find.textContaining(_en.quoteDepositAmountNoVat), chargesVat ? findsNothing : findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('an amount is asked in place of a share; what may not be asked is said at its field ($width)', (tester) async {
      final deposits = _Deposits();
      await _openAccepted(tester, deposits, width: width);
      await _ask(tester);
      await tester.enterText(find.byKey(const ValueKey('quote-deposit-share')), '100');
      await _tap(tester, 'quote-deposit-check');
      expect(find.text(_en.quoteDepositShareRefused), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('quote-deposit-share')), '33.333');
      await _tap(tester, 'quote-deposit-check');
      expect(find.text(_en.quoteDepositShareRefused), findsOneWidget, reason: 'at most two decimals');
      expect(deposits.asked, isEmpty, reason: 'nothing is asked of the server');
      await _tap(tester, 'quote-deposit-by-amount');
      await _tap(tester, 'quote-deposit-check');
      expect(find.text(_en.quoteDepositAmountRefused), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('quote-deposit-amount')), '50');
      await _tap(tester, 'quote-deposit-check');
      expect((deposits.asked.single as DepositAmount).cents, 5000);
      expect(find.byKey(const ValueKey('quote-deposit-document')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('where the country has no deposit invoice the sentence says it, and nothing can be issued', (tester) async {
    final deposits = _Deposits(refusal: const QuoteDepositRefusal(QuoteDepositRefusalKind.country));
    await _openAccepted(tester, deposits, width: 390);
    await _ask(tester);
    await _tap(tester, 'quote-deposit-check');
    expect(find.text(_en.refusalQuoteDepositCountry), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-deposit-issue')), findsNothing);
  });

  testWidgets('where only money received gets a deposit invoice the sentence says what to do instead', (tester) async {
    final deposits = _Deposits(refusal: const QuoteDepositRefusal(QuoteDepositRefusalKind.receivedOnly));
    await _openAccepted(tester, deposits, width: 390);
    await _ask(tester);
    await _tap(tester, 'quote-deposit-check');
    expect(find.text(_en.refusalDepositReceivedOnly), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-deposit-issue')), findsNothing);
  });

  testWidgets('a person who may not issue invoices is not offered a deposit', (tester) async {
    await _openAccepted(tester, _Deposits(), width: 1440, permissions: const {WorkspacePermission.viewFinances});
    expect(find.byKey(const ValueKey('quote-summary')), findsOneWidget);
    await _expectNotOffered(tester);
  });

  testWidgets('while standalone invoices are off no deposit is offered', (tester) async {
    await _openAccepted(tester, _Deposits(), width: 1440, standaloneOn: false);
    await _expectNotOffered(tester);
  });
}
