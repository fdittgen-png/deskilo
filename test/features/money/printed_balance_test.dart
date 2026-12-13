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

Invoice _invoice(String id, int totalCents, {String? creditOf}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-$id',
  issuedAt: DateTime(2026, 7, 31),
  title: '2026-07',
  period: creditOf == null ? '2026-07' : null,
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
