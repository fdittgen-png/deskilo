// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4892 — the printed documents say what is still owed, from the one balance
// the screens read ([invoiceBalanceOf]): the invoice (the shipped bands, the
// built-in sheet and the letter-standard layout), its reminder and the
// statement of the month it covers print the invoice total, what was paid and
// credited and what remains to pay, once a payment or a credit changed it;
// nothing paid, the total is the balance due, as it always printed.
import 'dart:typed_data';

import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/bill_pdf.dart';
import 'package:deskilo/features/money/domain/bill_sections.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/report_data_balance.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

final _en = AppLocalizationsEn();
final _strings = reportStringsOf(_en, formatLocale: 'en');
String _money(int cents) =>
    documentMoneyFormat('EUR', locale: 'en').formatMinor(cents);

Invoice _invoice(String id, int totalCents, {String? creditOf, bool spansMonths = false}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-$id',
  issuedAt: DateTime(2026, 7, 31),
  title: '2026-07',
  period: creditOf == null && !spansMonths ? '2026-07' : null,
  lines: [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: totalCents)],
  totalCents: totalCents,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '1 Rue Test, 34120 Pezenas',
  workspaceName: 'Test Space',
  workspaceAddress: '2 Place du Marche, 34120 Pezenas',
  issuerName: 'Flo',
  signature: 'f' * 64,
  creditOfInvoiceId: creditOf,
);

InvoiceMatch _match(String id, int paid, String resolution) => InvoiceMatch(
  invoiceId: id,
  paidCents: paid,
  resolution: resolution,
  matchedAt: DateTime(2026, 8, 10),
);

final _invoice120 = _invoice('i', 12000);

/// The three invoices of the issue, and one nothing moved.
final _cases = <String, (Invoice, InvoiceBalance)>{
  'partly paid': (
    _invoice120,
    invoiceBalanceOf(_invoice120, _match('i', 5000, 'under_accepted')),
  ),
  'credited': (
    _invoice120,
    invoiceBalanceOf(_invoice120, null,
        all: [_invoice120, _invoice('cn', -2000, creditOf: 'i')]),
  ),
  'refunded': (
    _invoice('av', -2000),
    invoiceBalanceOf(_invoice('av', -2000), _match('av', 2000, 'refunded')),
  ),
};

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Test Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'CODE123456',
  invoiceLegal: {'is_association': false},
);

/// Every table row of [report], a bold one led by '= '.
List<String> _rows(InvoiceReport report) => [
  for (final block in [...report.header, ...report.body, ...report.footer])
    ..._rowsOf(block),
];

List<String> _rowsOf(ReportBlock block) => switch (block) {
  ReportTableRow(:final cells, :final bold) => [
    '${bold ? '= ' : ''}${cells.where((c) => c.isNotEmpty).join(' | ')}',
  ],
  ReportColumns(:final columns) => [
    for (final column in columns)
      for (final inner in column) ..._rowsOf(inner),
  ],
  _ => const [],
};

Map<String, Object?> _invoiceData(Invoice invoice, InvoiceBalance? balance) => {
  ...invoiceReportData(_strings, invoice,
      reference: ActiveTaxReference.current, proforma: false, copy: true,
      workspace: _workspace),
  ...invoiceBalanceData(_strings, invoice.currency, balance),
};

/// What the remainder rows of [balance] read, in order.
List<String> _remainderRows(Invoice invoice, InvoiceBalance balance) => [
  '${_en.billInvoiceTotal} | ${_money(invoice.totalCents)} EUR',
  if (balance.creditedCents != 0)
    '${_en.billInvoiceCredited} | ${_money(-balance.creditedCents)}',
  if (balance.paidCents != 0)
    '${_en.billInvoicePaid} | ${_money(balance.paidCents)}',
  '= ${_en.billInvoiceRemaining} | ${_money(balance.remainingCents)} EUR',
];

void main() {
  setUpAll(initializeDateFormatting);

  test('the balances: partly paid owes 70, credited 100, refunded nothing', () {
    expect(
      {for (final e in _cases.entries) e.key: (e.value.$2.moved, e.value.$2.remainingCents)},
      {'partly paid': (true, 7000), 'credited': (true, 10000), 'refunded': (true, 0)},
    );
    expect(invoiceBalanceOf(_invoice120, null).moved, isFalse);
  });

  group('the shipped invoice bands', () {
    for (final MapEntry(key: name, value: (invoice, balance)) in _cases.entries) {
      test('a $name invoice prints what is still owed, not "Balance due"', () {
        final rows = _rows(renderReportBands(
          bands: defaultBandsForDoc('invoice', _en),
          data: _invoiceData(invoice, balance),
        )!);
        expect(rows, containsAllInOrder(_remainderRows(invoice, balance)));
        expect(rows.where((r) => r.contains(_en.invoiceBalance)), isEmpty);
      });
    }

    test('an invoice nothing was paid on prints its total as the balance due', () {
      final rows = _rows(renderReportBands(
        bands: defaultBandsForDoc('invoice', _en),
        data: _invoiceData(_invoice120, invoiceBalanceOf(_invoice120, null)),
      )!);
      expect(rows, contains('= ${_en.invoiceBalance} | ${_money(12000)} EUR'));
      expect(rows.where((r) => r.contains(_en.billInvoiceRemaining)), isEmpty);
    });
  });

  group('the reminder', () {
    for (final MapEntry(key: name, value: (invoice, balance)) in _cases.entries) {
      test('of a $name invoice asks for what is still owed', () {
        for (final level in [1, 2, 3]) {
          final rows = _rows(renderReportBands(
            bands: defaultReminderBands(level, _en),
            data: reminderReportData(
              _strings,
              ReminderFacts(now: DateTime(2026, 9, 10), workspace: _workspace,
                  balance: balance),
              invoice,
              level: level,
              reference: ActiveTaxReference.current,
            ),
          )!);
          expect(rows, containsAllInOrder(_remainderRows(invoice, balance)),
              reason: 'level $level');
          expect(rows.where((r) => r.contains(_en.invoiceBalance)), isEmpty);
        }
      });
    }
  });

  group('the statement of the month the invoice covers', () {
    const statement = Statement(
      period: '2026-07', subscriptionPct: 100, feeCents: 12000,
      includedHalfDays: 18, openDays: 21, usedHalfDays: 9, extraHalfDays: 0,
      overageCents: 0, creditsCents: 0, balanceCents: -12000,
    );
    for (final name in ['partly paid', 'credited']) {
      final (invoice, balance) = _cases[name]!;
      final settlement = (
        invoice: invoice,
        match: null,
        lifecycle: InvoiceLifecycle.partiallyPaid,
        balance: balance,
        monthRemainingCents: balance.remainingCents,
        documents: const <PeriodDocument>[],
      );

      test('a $name month prints the remainder as its balance (bands)', () {
        final data = statementReportData(
          _strings,
          StatementFacts(statement: statement, workspaceName: 'Test Space',
              memberName: 'Ana Martin', periodLabel: 'July 2026',
              currencyCode: 'EUR', settlement: settlement),
          reference: ActiveTaxReference.current,
        );
        expect(data['total'], _money(balance.remainingCents));
        expect(data['remaining_to_pay'], _money(balance.remainingCents));
      });

      test('a $name month prints the remainder as its balance (bill)', () {
        final rows = _rows(buildBillReport(BillDocument(
          statement: statement,
          sections: buildBillSections(period: '2026-07', memberId: 'member-1',
              ledger: const [], pendingEvents: const [], nowPeriod: '2026-08'),
          currencyCode: 'EUR', workspaceName: 'Test Space',
          memberName: 'Ana Martin', periodLabel: 'July 2026',
          strings: _billStrings, locale: 'en', settlement: settlement,
        )));
        expect(rows, contains('= Balance | Outstanding | '
            '${_money(-balance.remainingCents)}'));
        expect(rows, contains(balance.paidCents != 0
            ? 'Paid so far | ${_money(balance.paidCents)}'
            : 'Credited | ${_money(-balance.creditedCents)}'));
      });
    }

    test('without an invoice the ledger balance prints, as before', () {
      final rows = _rows(buildBillReport(BillDocument(
        statement: statement,
        sections: buildBillSections(period: '2026-07', memberId: 'member-1',
            ledger: const [], pendingEvents: const [], nowPeriod: '2026-08'),
        currencyCode: 'EUR', workspaceName: 'Test Space',
        memberName: 'Ana Martin', periodLabel: 'July 2026',
        strings: _billStrings, locale: 'en',
      )));
      expect(rows, contains('= Balance | Outstanding | ${_money(-12000)}'));
    });
  });

  // #4957 -- one set of documents, read by every surface: the phone and the desk (monthBalanceCents), the bill PDF the
  // document list prints, and the exported statement. Each states the same balance, and paid and credited for the
  // same documents that balance counts.
  group('#4957 -- every surface reads the month from the same documents', () {
    const statement = Statement(
      period: '2026-07', subscriptionPct: 100, feeCents: 12000,
      includedHalfDays: 18, openDays: 21, usedHalfDays: 9, extraHalfDays: 0,
      overageCents: 0, creditsCents: 0, balanceCents: -12345,
    );
    final sub = _invoice('s', 10000).copyWith(kind: InvoiceKind.subscription);
    final usage = _invoice('u', 2000).copyWith(kind: InvoiceKind.usage, issuedAt: DateTime(2026, 8));
    final paidUsage = {'u': _match('u', 2000, 'exact')};
    final cases = <String, (List<Invoice>, Map<String, InvoiceMatch>, int)>{
      'an unpaid subscription beside a paid usage': ([sub, usage], paidUsage, -10000),
      'the same, the usage issued first': ([sub.copyWith(issuedAt: DateTime(2026, 8, 2)), usage], paidUsage, -10000),
      'the same, issued at one instant': ([sub, usage.copyWith(issuedAt: sub.issuedAt)], paidUsage, -10000),
      'a partial payment and a linked credit': (
        [sub, usage, _invoice('c', -1000, creditOf: 's')],
        {...paidUsage, 's': _match('s', 3000, 'under_accepted')},
        -6000,
      ),
      'a pending payment closes nothing': ([sub, usage], {...paidUsage, 's': _match('s', 10000, 'exact').copyWith(status: 'pending')}, -10000),
      'a replaced subscription counts its replacement only': (
        [sub, _invoice('r', 9000).copyWith(kind: InvoiceKind.subscription, replacesInvoiceId: 's'), usage],
        paidUsage,
        -9000,
      ),
      'a voided subscription owes nothing': ([sub.copyWith(voidedAt: DateTime(2026, 8, 3)), usage], const {}, -2000),
      'a subscription folded into a settlement counts once, the settlement not at all': (
        [
          sub.copyWith(settledByInvoiceId: 'set'),
          _invoice('set', 10000, spansMonths: true).copyWith(kind: InvoiceKind.settlement),
          usage,
        ],
        paidUsage,
        -10000,
      ),
      'another member\'s documents are not this bill\'s': (
        [sub, usage, _invoice('o', 5000).copyWith(memberId: 'member-2')],
        paidUsage,
        -10000,
      ),
      'a document in another currency is never added': (
        [sub, usage, _invoice('chf', 7000).copyWith(currency: 'CHF')],
        paidUsage,
        -10000,
      ),
      'no invoice: the ledger balance': (const [], const {}, -12345),
    };

    for (final MapEntry(key: name, value: (invoices, matches, expected)) in cases.entries) {
      test(name, () {
        final settlement = settlementOfPeriod('2026-07', 'member-1', invoices, matches, currency: 'EUR');
        // The phone and the desk.
        expect(monthBalanceCents(statement.balanceCents, settlement), expected, reason: 'phone and desk');
        // The bill PDF of the document list.
        final rows = _rows(buildBillReport(BillDocument(
          statement: statement,
          sections: buildBillSections(period: '2026-07', memberId: 'member-1',
              ledger: const [], pendingEvents: const [], nowPeriod: '2026-08'),
          currencyCode: 'EUR', workspaceName: 'Test Space',
          memberName: 'Ana Martin', periodLabel: 'July 2026',
          strings: _billStrings, locale: 'en', settlement: settlement,
        )));
        expect(rows, contains('= Balance | Outstanding | ${_money(expected)}'), reason: 'bill PDF');
        // The exported statement.
        final data = statementReportData(
          _strings,
          StatementFacts(statement: statement, workspaceName: 'Test Space',
              memberName: 'Ana Martin', periodLabel: 'July 2026',
              currencyCode: 'EUR', settlement: settlement),
          reference: ActiveTaxReference.current,
        );
        expect(data['total'], _money(-expected), reason: 'exported statement');
        // Paid and credited: the same documents on paper as in the balance.
        if (settlement != null) {
          final month = monthBalanceOf(settlement);
          expect(month.remainingCents, -expected);
          if (month.moved && month.paidCents != 0) {
            expect(rows, contains('Paid so far | ${_money(month.paidCents)}'));
            expect(data['paid_so_far'], _money(month.paidCents));
          }
          if (month.moved && month.creditedCents != 0) {
            expect(rows, contains('Credited | ${_money(-month.creditedCents)}'));
            expect(data['credited'], _money(-month.creditedCents));
          }
        }
      });
    }

    test('the subscription\'s partial payment and credit print beside the usage that came later', () {
      final settlement = settlementOfPeriod('2026-07', 'member-1', [sub, usage, _invoice('c', -1000, creditOf: 's')],
          {...paidUsage, 's': _match('s', 3000, 'under_accepted')}, currency: 'EUR')!;
      expect(settlement.invoice.id, 'u', reason: 'the latest document is the usage');
      final month = monthBalanceOf(settlement);
      expect((month.paidCents, month.creditedCents, month.remainingCents), (5000, 1000, 6000));
    });
  });

  // #4959 -- a €100 subscription with €30 matched under a resolution this app does not know (a newer wire value), beside
  // an unpaid €20 usage: no surface says paid, invents €70 due, or leaves the gap unsaid.
  group('#4959 -- a document awaiting verification is said on every surface of the month', () {
    const statement = Statement(
      period: '2026-07', subscriptionPct: 100, feeCents: 12000,
      includedHalfDays: 18, openDays: 21, usedHalfDays: 9, extraHalfDays: 0,
      overageCents: 0, creditsCents: 0, balanceCents: -12345,
    );
    final sub = _invoice('s', 10000).copyWith(kind: InvoiceKind.subscription);
    final usage = _invoice('u', 2000).copyWith(kind: InvoiceKind.usage, issuedAt: DateTime(2026, 8));
    PeriodSettlement? month(String resolution) => settlementOfPeriod(
        '2026-07', 'member-1', [sub, usage], {'s': _match('s', 3000, resolution)}, currency: 'EUR');
    List<String> billRows(PeriodSettlement? settlement) => _rows(buildBillReport(BillDocument(
      statement: statement,
      sections: buildBillSections(period: '2026-07', memberId: 'member-1',
          ledger: const [], pendingEvents: const [], nowPeriod: '2026-08'),
      currencyCode: 'EUR', workspaceName: 'Test Space',
      memberName: 'Ana Martin', periodLabel: 'July 2026',
      strings: _billStrings, locale: 'en', settlement: settlement,
    )));
    Map<String, Object?> export(PeriodSettlement? settlement) => statementReportData(
      _strings,
      StatementFacts(statement: statement, workspaceName: 'Test Space',
          memberName: 'Ana Martin', periodLabel: 'July 2026',
          currencyCode: 'EUR', settlement: settlement),
      reference: ActiveTaxReference.current,
    );

    test('a newer wire value: the balance holds what is known, and says what it leaves out', () {
      final settlement = month('over_split_future');
      expect(monthCoverageIncomplete(settlement), isTrue);
      expect(monthBalanceCents(statement.balanceCents, settlement), -2000, reason: 'never -€90: no €70 is invented');
      final rows = billRows(settlement);
      expect(rows, contains('= Balance | Awaiting verification | ${_money(-2000)}'));
      expect(rows, contains('Not in this balance: a document awaiting verification'));
      expect(rows.where((r) => r.contains('Settled')), isEmpty);
      expect(export(settlement)['remaining_to_pay'], _strings.awaitingVerification);
    });

    test('a missing resolution reads as unknown too', () {
      final settlement = settlementOfPeriod('2026-07', 'member-1', [sub, usage],
          {'s': _match('s', 3000, 'exact').copyWith(resolution: '')}, currency: 'EUR');
      expect(monthCoverageIncomplete(settlement), isTrue);
    });

    test('read again under a known resolution, it recovers without counting anything twice', () {
      final settlement = month('under_accepted');
      expect(monthCoverageIncomplete(settlement), isFalse);
      expect(monthBalanceCents(statement.balanceCents, settlement), -(7000 + 2000));
      final rows = billRows(settlement);
      expect(rows, contains('= Balance | Outstanding | ${_money(-9000)}'));
      expect(rows, contains('Paid so far | ${_money(3000)}'));
      expect(export(settlement)['remaining_to_pay'], _money(9000));
    });

    testWidgets('the printed invoice says awaiting verification, never a remainder of €70', (tester) async {
      final invoice = _invoice('s', 10000);
      final balance = invoiceBalanceOf(invoice, _match('s', 3000, 'over_split_future'));
      final text = (await _print(tester, invoice, balance, positioned: false)).replaceAll(RegExp('[  ]'), ' ');
      expect(text, contains(_en.invoiceStatusUnverified));
      expect(text, isNot(contains(_money(7000))));
    });
  });

  group('the printed invoice PDF', () {
    for (final positioned in [false, true]) {
      final engine = positioned ? 'letter-standard layout' : 'built-in sheet';
      for (final MapEntry(key: name, value: (invoice, balance)) in _cases.entries) {
        testWidgets('a $name invoice, $engine: total, paid, credited, remaining',
            (tester) async {
          final text = (await _print(tester, invoice, balance, positioned: positioned))
              .replaceAll(RegExp('[  ]'), ' ');
          for (final word in [
            _en.billInvoiceTotal,
            _en.billInvoiceRemaining,
            if (balance.paidCents != 0) _en.billInvoicePaid,
            if (balance.creditedCents != 0) _en.billInvoiceCredited,
          ]) {
            expect(text, contains(word));
          }
          expect(text, isNot(contains(_en.invoiceBalance)));
          expect(text, contains(_money(balance.remainingCents).replaceAll(RegExp('[  ]'), ' ')));
        });
      }

      testWidgets('an unpaid invoice, $engine: the total is the balance due',
          (tester) async {
        final text = await _print(tester, _invoice120, null, positioned: positioned);
        // Once, over the total: the lines' amount column says its own word.
        expect(_en.invoiceBalance.allMatches(text), hasLength(1));
        expect(text, contains(_en.reportColTotal));
        expect(text, isNot(contains(_en.billInvoiceRemaining)));
      });
    }
  });
}

const _billStrings = BillPdfStrings(
  title: 'Monthly bill', subscription: 'Subscription', entitlement: '',
  overage: '', accessorySupplements: '', services: '', servicesTotal: '',
  serviceFallback: '', packages: '', openPositions: '', pendingBadge: '',
  paymentsCredits: '', paymentFallback: '', expenseFallback: '',
  adjustmentFallback: '', eventPayment: '', eventExpense: '',
  eventAdjustment: '', balance: 'Balance', settled: 'Settled',
  outstanding: 'Outstanding', paidSoFar: 'Paid so far', credited: 'Credited',
  unverified: 'Awaiting verification', incomplete: 'Not in this balance: a document awaiting verification',
);

/// [invoice] printed through the app's own document path, as its text.
Future<String> _print(
  WidgetTester tester,
  Invoice invoice,
  InvoiceBalance? balance, {
  required bool positioned,
}) async {
  Uint8List? bytes;
  final workspace = Workspace(
    id: 'ws-1', name: 'Test Space', countryCode: 'FR', currencyCode: 'EUR',
    timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en',
    environment: 'prod',
    featureFlags: {
      'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
      'reportLayouts': positioned, 'letterStandard': positioned,
    },
  );
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('go'),
        onPressed: () async {
          final pdf = await buildInvoicePdfFile(
            context,
            invoice.copyWith(documentLanguage: 'en', formatLocale: 'en'),
            InvoicePdfFileOptions(reference: ActiveTaxReference.current,
                workspace: workspace, copy: true, balance: balance),
          );
          bytes = Uint8List.fromList(pdf.bytes);
        },
        child: const Text('go'),
      ),
    ),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('go')));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return pdfPageLines(bytes!).join(' ');
}
