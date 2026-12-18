// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5220 -- one payment instruction per invoice: the terms are printed once, and an invoice without terms of its own
// states the delay it was issued with, never "on receipt" beside a later due date; the invoice sheet says the day it
// falls due. #5221 -- the quick preview names the invoice chosen, not "your newest"; the sheet states the prices as
// gross, the net, the VAT they include and the total, each figure read with its label. On a phone and on a desk.
import 'package:deskilo/features/money/domain/invoice_due_terms.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/presentation/report_defaults_invoice.dart';
import 'package:deskilo/features/money/presentation/report_preset_style.dart';
import 'package:deskilo/features/money/presentation/report_sample_data.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/report_preview.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
final _strings = reportStringsOf(_en, formatLocale: 'en');
final _issued = DateTime(2026, 3, 31);

/// Every text a rendered report prints, in order.
List<String> _texts(List<ReportBlock> blocks) => [
  for (final b in blocks)
    ...switch (b) {
      ReportText(:final text) || ReportMuted(:final text) || ReportHeading(:final text) => [text],
      ReportSubheading(:final text) => [text],
      ReportTableRow(:final cells) => cells,
      ReportColumns(:final columns) => [for (final c in columns) ..._texts(c)],
      _ => const <String>[],
    },
];

// The March invoice of the Demo's Berlin practice, in short: gross prices at 19 %, several units on a line, frozen
// due fourteen days after its issue.
Invoice _march({DateTime? dueOn}) => Invoice(
  id: 'inv-practice-03',
  workspaceId: 'ws-7',
  memberId: 'member-1',
  number: 'PRACTICE-2026-03-5',
  issuedAt: _issued,
  dueOn: dueOn,
  period: '2026-03',
  title: 'March',
  lines: const [
    InvoiceLine(kind: 'service', label: 'Written opinion', quantity: 5, amountCents: 150000, vatPercent: 19),
    InvoiceLine(kind: 'service', label: 'Monthly advisory retainer', amountCents: 36000, vatPercent: 19),
  ],
  totalCents: 186000,
  // frozen at issue: 186000 gross at 19 %
  vatTotals: const [
    InvoiceVatTotal(percent: 19, category: 'S', grossCents: 186000, netCents: 156303, vatCents: 29697),
  ],
  currency: 'EUR',
  memberName: 'Bruno Kessler',
  memberAddress: '',
  workspaceName: 'Lindner Beratung',
  workspaceAddress: '',
  issuerName: 'Lindner Beratung',
  signature: 'f' * 64,
);

Future<void> _openSheet(WidgetTester tester, Size size, Invoice invoice) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), money: DemoMoney()),
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(invoice: invoice, match: null, canIssue: false, isEu: true),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, String key) => tester.scrollUntilVisible(
  find.byKey(ValueKey(key)),
  120,
  scrollable: find.byType(Scrollable).last,
);

void main() {
  group('#5220 the terms an invoice prints', () {
    const fallback = QualifiedClause('Payment on receipt.', ClauseBasis.statutoryDefault);

    test('without terms of its own, the delay it was issued with', () {
      expect(
        coherentPaymentTerms(_strings, fallback, issuedAt: _issued, dueAt: DateTime(2026, 4, 14)),
        _en.paymentTermsClauseDue(14),
      );
    });

    test('due on its issue day: payment on receipt', () {
      expect(coherentPaymentTerms(_strings, fallback, issuedAt: _issued, dueAt: _issued), fallback.text);
    });

    test('no due date known: the default wording, as before', () {
      expect(coherentPaymentTerms(_strings, fallback, issuedAt: _issued), fallback.text);
    });

    test('terms of its own (the owner\'s, a customer\'s, a profile\'s) are printed as written', () {
      const own = QualifiedClause('Payable within 30 days by bank transfer.', ClauseBasis.owner);
      expect(coherentPaymentTerms(_strings, own, issuedAt: _issued, dueAt: DateTime(2026, 4, 14)), own.text);
      const custom = QualifiedClause('', ClauseBasis.none);
      expect(coherentPaymentTerms(_strings, custom, issuedAt: _issued, dueAt: DateTime(2026, 4, 14)), '');
    });

    for (final style in ReportPresetStyle.values) {
      test('the ${style.name} invoice says its terms once', () {
        final data = sampleReportData(_en);
        final terms = data['payment_terms']! as String;
        final report = renderReportBands(bands: invoicePresetBands(_en, style), data: data)!;
        final printed = _texts([...report.header, ...report.body, ...report.footer]);
        expect(printed.where((t) => t.contains(terms)), hasLength(1), reason: style.name);
      });
    }
  });

  group('#5221 the quick preview names what it shows', () {
    testWidgets('a preview of real data never claims to be the newest invoice', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(),
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showReportQuickPreview(
                  context,
                  report: renderReportBands(
                    bands: invoicePresetBands(_en, ReportPresetStyle.classic),
                    data: sampleReportData(_en),
                  )!,
                  simulated: false,
                  title: _en.reportPreviewOfInvoice('PRACTICE-2026-03-5', 'March 2026'),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(_en.reportPreviewOfInvoice('PRACTICE-2026-03-5', 'March 2026')), findsOneWidget);
      expect(find.text(_en.reportPreviewTitle), findsNothing);
    });
  });

  for (final size in const [Size(390, 844), Size(1366, 900)]) {
    group('the invoice sheet (${size.width.toInt()} wide)', () {
      testWidgets('#5220 says the day it falls due beside Open', (tester) async {
        await _openSheet(tester, size, _march(dueOn: DateTime(2026, 4, 14)));
        expect(find.byKey(const ValueKey('invoice-detail-due')), findsOneWidget);
        expect(find.textContaining('Apr 14, 2026'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5221 gross prices, the net, the VAT they include and the total, each with its label',
          (tester) async {
        await _openSheet(tester, size, _march());
        await _reveal(tester, 'invoice-detail-gross-basis');
        expect(find.text(_en.invoiceDetailPricesIncludeVat), findsOneWidget);
        await _reveal(tester, 'invoice-detail-line-measure-0');
        expect(
          tester.widget<Text>(find.byKey(const ValueKey('invoice-detail-line-measure-0'))).data,
          _en.commercialLineMeasure('5', '€300.00'),
          reason: 'several units state their quantity and unit price, as the PDF prints them',
        );
        await _reveal(tester, 'invoice-detail-total');
        final net = find.byKey(const ValueKey('invoice-detail-net'));
        expect(find.descendant(of: net, matching: find.text(_en.vatPdfNet)), findsOneWidget);
        // 186000 gross at 19 %: 156303 net, 29697 VAT
        expect(find.descendant(of: net, matching: find.text('€1,563.03')), findsOneWidget);
        final vat = find.byKey(const ValueKey('invoice-detail-vat-19.0'));
        expect(find.descendant(of: vat, matching: find.text(_en.invoiceDetailVatIncluded('19%'))), findsOneWidget);
        expect(find.descendant(of: vat, matching: find.text('€296.97')), findsOneWidget);
        expect(find.text(_en.invoiceDetailTotalGross), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const ValueKey('invoice-detail-total'))).data, '€1,860.00');
        // a reader hears each label with its figure
        final handle = tester.ensureSemantics();
        expect(
          tester.getSemantics(net),
          matchesSemantics(label: '${_en.vatPdfNet}\n€1,563.03'),
        );
        handle.dispose();
        expect(tester.takeException(), isNull);
      });
    });
  }
}
