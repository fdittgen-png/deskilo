// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4854, #4851, #4863 — what an invoice still owes has one definition
// ([invoiceBalanceOf]): its total less what was paid and what its credit
// notes credited. The invoice sheet calls the total the total and shows what
// remains; the statement reads the same balance on the phone (390) and at the
// desk (1440), so a paid month never reads "owed"; and a desk tile is a button
// only where pressing it changes the table.
import 'package:deskilo/core/time/business_calendar.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/money_face.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/invoice_status.dart';
import 'package:deskilo/features/money/presentation/widgets/bill_view.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sections.dart';
import 'package:deskilo/features/money/presentation/widgets/statement_desk.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

Invoice _invoice(String id, int totalCents, {String? creditOf}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'U-$id',
  issuedAt: kTestNow,
  title: kTestPeriod,
  period: creditOf == null ? kTestPeriod : null,
  lines: const [],
  totalCents: totalCents,
  currency: 'EUR',
  memberName: 'Chiara Rossi',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  creditOfInvoiceId: creditOf,
);

InvoiceMatch _match(String id, int paid, String resolution) => InvoiceMatch(
  invoiceId: id,
  paidCents: paid,
  resolution: resolution,
  matchedAt: kTestNow,
);

// The month's ledger reads owed (the payment that cleared the invoice is of
// a later month, #3671): only the invoice can say the month is settled.
final _statement = Statement(
  period: kTestPeriod,
  subscriptionPct: 100,
  feeCents: 10080,
  includedHalfDays: 18,
  openDays: 21,
  usedHalfDays: 9,
  extraHalfDays: 0,
  overageCents: 0,
  creditsCents: 0,
  balanceCents: -10080,
);

void main() {
  final en = AppLocalizationsEn();

  group('invoiceBalanceOf', () {
    test('a partly paid invoice owes its total less what was paid', () {
      final b = invoiceBalanceOf(
        _invoice('i', 22655),
        _match('i', 11327, 'under_accepted'),
      );
      expect((b.totalCents, b.paidCents, b.remainingCents), (22655, 11327, 11328));
      expect(b.showsRemainder, isTrue);
    });

    test('an original states the payment made with the sale, and no later or waiting one', () {
      final sale = _invoice('sale', 12000);
      InvoiceMatch paid(DateTime at, String resolution) =>
          InvoiceMatch(invoiceId: 'sale', paidCents: 12000, resolution: resolution, matchedAt: at);
      DateTime day(DateTime at) => businessDayOf(null, at);
      expect(balancePaidWithSale(sale, paid(kTestNow, 'exact'), dayOf: day)?.paidCents, 12000);
      expect(balancePaidWithSale(sale, paid(kTestNow.add(const Duration(days: 1)), 'exact'), dayOf: day), isNull);
      expect(balancePaidWithSale(sale, null, dayOf: day), isNull);
    });

    test('a refunded credit note owes nothing; open, the workspace owes it', () {
      final note = _invoice('av', -2000);
      expect(invoiceBalanceOf(note, _match('av', 2000, 'refunded')).remainingCents, 0);
      expect(invoiceBalanceOf(note, null).remainingCents, -2000);
      expect(invoiceBalanceOf(note, null).showsRemainder, isFalse);
    });

    test('a credited invoice owes its total less what its live credit notes '
        'gave back, never less than nothing', () {
      final invoice = _invoice('i', 10000);
      final all = [
        invoice,
        _invoice('cn', -648, creditOf: 'i'),
        _invoice('other', -999, creditOf: 'x'),
      ];
      final open = invoiceBalanceOf(invoice, null, all: all);
      expect((open.creditedCents, open.remainingCents), (648, 9352));
      expect(open.showsRemainder, isTrue);
      final partly = invoiceBalanceOf(
        invoice,
        _match('i', 5000, 'under_accepted'),
        all: all,
      );
      expect(partly.remainingCents, 10000 - 5000 - 648);
      final over = invoiceBalanceOf(
        invoice,
        null,
        all: [invoice, _invoice('big', -12000, creditOf: 'i')],
      );
      expect(over.remainingCents, 0);
      expect(invoiceBalanceOf(invoice, _match('i', 10000, 'exact'), all: all).remainingCents, 0);
    });

    test('the statement and the journey read the same balance', () {
      final invoice = _invoice('i', 7000);
      final match = _match('i', 3000, 'under_accepted');
      final settlement = settlementOfPeriod(kTestPeriod, 'member-1', [invoice], {'i': match}, monthLines: const [])!;
      expect(settlement.balance.remainingCents, 4000);
      expect(monthBalanceCents(-9999, settlement), -4000);
      expect(monthBalanceCents(-9999, null), -9999);
    });
  });

  testWidgets('the invoice sheet calls the total the total and shows what was '
      'paid and what remains', (tester) async {
    final invoice = _invoice('i', 22655);
    final sections = InvoiceDetailSections(
      invoice: invoice,
      canIssue: true,
      isEu: false,
      reminder: null,
      replacedByNumber: '',
      transmission: null,
      journey: null,
      balance: invoiceBalanceOf(invoice, _match('i', 11327, 'under_accepted')),
    );
    await pumpStateScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ListView(
            children: sections.amounts(context, association: false),
          ),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.pump();
    expect(find.text(en.invoiceBalance), findsNothing);
    expect(find.text(en.billInvoiceTotal), findsOneWidget);
    expect(find.text(en.billInvoicePaid), findsOneWidget);
    final remaining = find.descendant(
      of: find.byKey(const ValueKey('invoice-balance-remaining')),
      matching: find.textContaining('113.28'),
    );
    expect(remaining, findsOneWidget);
  });

  for (final paid in [true, false]) {
    final settlement = settlementOfPeriod(
      kTestPeriod,
      'member-1',
      [_invoice('m', 10080)],
      {if (paid) 'm': _match('m', 10080, 'exact')}, monthLines: const [],
    );
    final expected = paid ? '€0.00' : '-€100.80';

    testWidgets('${paid ? 'a paid' : 'an open'} month reads $expected on the '
        'phone (390)', (tester) async {
      await pumpStateScreen(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BillView(
              statement: _statement,
              ledger: const [],
              pendingMoneyEvents: const [],
              currencyCode: 'EUR',
              memberId: 'member-1',
              nowPeriod: kTestPeriod,
              settlement: settlement,
              face: MoneyFace.statement,
            ),
          ),
        ),
        overrides: standardTestOverrides(),
        size: const Size(390, 844),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('bill-invoice-card')), findsOneWidget);
      expect(find.text(expected), findsWidgets);
      expect(find.text(en.billOutstanding), paid ? findsNothing : findsOneWidget);
    });

    testWidgets('${paid ? 'a paid' : 'an open'} month reads $expected at the '
        'desk (1440) too, with its invoice', (tester) async {
      await pumpStateScreen(
        tester,
        Scaffold(
          body: StatementDesk(
            statement: _statement,
            currencyCode: 'EUR',
            settlement: settlement,
          ),
        ),
        overrides: standardTestOverrides(),
        size: const Size(1440, 900),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('statement-desk-balance'))).data,
        expected,
      );
      expect(find.byKey(const ValueKey('bill-invoice-card')), findsOneWidget);
      expect(
        find.text(en.statementDeskBalanceOwed),
        paid ? findsNothing : findsOneWidget,
        reason: 'a paid month is never "owed"',
      );
    });
  }

  testWidgets('without a lines table no desk tile is a button', (tester) async {
    await pumpStateScreen(
      tester,
      Scaffold(body: StatementDesk(statement: _statement, currencyCode: 'EUR')),
      overrides: standardTestOverrides(),
      size: const Size(1440, 900),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('statement-desk-no-movements')), findsOneWidget);
    for (final key in ['overage', 'subscription', 'credits']) {
      final tile = find.byKey(ValueKey('statement-desk-tile-$key'));
      expect(tester.widget<InkWell>(tile).onTap, isNull, reason: key);
    }
  });

  group('#4959 -- the month says when a document awaits verification', () {
    final unverifiedMonth = settlementOfPeriod(kTestPeriod, 'member-1', [_invoice('s', 10000)],
        {'s': InvoiceMatch(invoiceId: 's', paidCents: 3000, resolution: 'over_split_future', matchedAt: kTestNow)}, monthLines: const []);

    testWidgets('on the phone: never settled, and the gap said', (tester) async {
      await pumpStateScreen(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: BillView(
              statement: _statement,
              ledger: const [],
              pendingMoneyEvents: const [],
              currencyCode: 'EUR',
              memberId: 'member-1',
              nowPeriod: kTestPeriod,
              settlement: unverifiedMonth,
              face: MoneyFace.statement,
            ),
          ),
        ),
        overrides: standardTestOverrides(),
        size: const Size(390, 844),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('bill-balance-incomplete')), findsOneWidget);
      expect(find.text(en.billSettled), findsNothing);
    });

    testWidgets('at the desk: the balance tile says it', (tester) async {
      await pumpStateScreen(
        tester,
        Scaffold(body: StatementDesk(statement: _statement, currencyCode: 'EUR', settlement: unverifiedMonth)),
        overrides: standardTestOverrides(),
        size: const Size(1440, 900),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text(en.billBalanceIncomplete), findsOneWidget);
      expect(find.text(en.statementDeskBalanceSettled), findsNothing);
    });
  });

  group('#4957 -- the month owes what every effective document of it still owes', () {
    final subscription = _invoice('s', 10000).copyWith(kind: InvoiceKind.subscription);
    final usage = _invoice('u', 2000).copyWith(kind: InvoiceKind.usage);
    int? month(List<Invoice> invoices, Map<String, InvoiceMatch> matches) =>
        monthBalanceCents(-12345, settlementOfPeriod(kTestPeriod, 'member-1', invoices, matches, monthLines: const []));

    test('an unpaid subscription beside a paid usage still owes the subscription, in either order', () {
      final paidUsage = {'u': _match('u', 2000, 'exact')};
      for (final (a, b) in [
        (subscription, usage.copyWith(issuedAt: kTestNow.add(const Duration(days: 1)))),
        (subscription.copyWith(issuedAt: kTestNow.add(const Duration(days: 1))), usage),
        (subscription, usage),
      ]) {
        expect(month([a, b], paidUsage), -10000);
        expect(month([b, a], paidUsage), -10000);
      }
    });

    test('a partial payment and a linked credit are each counted once', () {
      final credit = _invoice('c', -1000, creditOf: 's');
      final matches = {'s': _match('s', 3000, 'under_accepted'), 'u': _match('u', 2000, 'exact')};
      expect(month([subscription, usage, credit], matches), -6000);
    });

    test('a voided document owes nothing of the month', () {
      expect(month([subscription.copyWith(voidedAt: kTestNow), usage], const {}), -2000);
    });

    test('the breakdown lists each effective document once, oldest first, its linked credit inside it', () {
      final later = usage.copyWith(issuedAt: kTestNow.add(const Duration(days: 1)));
      final credit = _invoice('c', -1000, creditOf: 's');
      final matches = {'s': _match('s', 3000, 'under_accepted'), 'u': _match('u', 2000, 'exact')};
      final s = settlementOfPeriod(kTestPeriod, 'member-1', [later, credit, subscription], matches, monthLines: const [])!;
      expect([for (final d in s.documents) d.invoice.id], ['s', 'u']);
      expect([for (final d in s.documents) d.balance.remainingCents], [6000, 0]);
      expect(s.documents.fold<int>(0, (sum, d) => sum + d.balance.remainingCents), s.monthRemainingCents);
    });

    test('a replaced or voided document is not in the breakdown', () {
      final replacement = _invoice('r', 10000).copyWith(kind: InvoiceKind.subscription, replacesInvoiceId: 's');
      final s = settlementOfPeriod(
          kTestPeriod, 'member-1', [subscription, replacement, usage.copyWith(voidedAt: kTestNow)], const {}, monthLines: const [])!;
      expect([for (final d in s.documents) d.invoice.id], ['r']);
    });

    Future<GoRouter> pumpBill(WidgetTester tester, PeriodSettlement settlement) async {
      final router = GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: SingleChildScrollView(
              child: BillView(
                statement: _statement,
                ledger: const [],
                pendingMoneyEvents: const [],
                currencyCode: 'EUR',
                memberId: 'member-1',
                nowPeriod: kTestPeriod,
                settlement: settlement,
                face: MoneyFace.statement,
              ),
            ),
          ),
        ),
        GoRoute(path: '/invoices/:id', builder: (_, state) => Text('opened ${state.pathParameters['id']}')),
      ]);
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: standardTestOverrides(),
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      return router;
    }

    testWidgets('the bill shows each document of the month with what it owes, and a tap opens it', (tester) async {
      final settlement = settlementOfPeriod(
          kTestPeriod, 'member-1', [subscription, usage], {'u': _match('u', 2000, 'exact')}, monthLines: const [])!;
      await pumpBill(tester, settlement);
      expect(tester.takeException(), isNull);
      expect(find.text(en.billMonthDocuments), findsOneWidget);
      expect(find.byKey(const ValueKey('bill-invoice-doc-s')), findsOneWidget);
      expect(find.byKey(const ValueKey('bill-invoice-doc-u')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const ValueKey('bill-month-remaining')), matching: find.text('€100.00')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('bill-invoice-doc-s')));
      await tester.pumpAndSettle();
      expect(find.text('opened s'), findsOneWidget);
    });

    testWidgets('a month of one document keeps its own card', (tester) async {
      await pumpBill(tester, settlementOfPeriod(kTestPeriod, 'member-1', [subscription], const {}, monthLines: const [])!);
      expect(find.text(en.billMonthDocuments), findsNothing);
      expect(find.text(en.billInvoiceCard('U-s')), findsOneWidget);
    });
  });
}
