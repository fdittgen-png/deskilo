// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The paper a customer receives says what a French invoice has to say, and the
// preview on the screen says it in the same lines.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/credit_transfer_code.dart';
import 'package:deskilo/features/money/domain/credit_transfer_code_pdf.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/customer_quote_lines.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart' show buildBandedLetterPdf;
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_on_screen.dart';
import 'package:deskilo/features/money/presentation/invoice_paper_data.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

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

/// [text] without blanks and capitals: a PDF breaks a line where it has to, a French number holds its own kinds of
/// space, and a heading or the town of a postal address is set in capitals.
String _bare(String text) => text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// Two lines sold at [rate] per cent, prices with the tax in them.
Invoice _sold({double rate = 20}) {
  final net = rate == 0 ? 15600 : 13000;
  return Invoice(
    id: 'inv-1', workspaceId: 'w1', memberId: 'm1', number: 'F-2027-014',
    issuedAt: DateTime.utc(2027, 1, 4, 9), dueOn: DateTime(2027, 2, 3), period: '2027-01', title: '2027-01',
    lines: [
      InvoiceLine(kind: 'service', label: 'Pose de parquet', quantity: 2, amountCents: 13200, vatPercent: rate),
      InvoiceLine(kind: 'service', label: 'Plinthes', quantity: 6, amountCents: 2400, vatPercent: rate),
    ],
    totalCents: 15600,
    vatTotals: [InvoiceVatTotal(percent: rate, category: rate == 0 ? 'E' : 'S', grossCents: 15600, netCents: net, vatCents: 15600 - net)],
    currency: 'EUR', memberName: 'Claire Morel', memberAddress: '12 rue des Lilas\n34120 Pézenas',
    workspaceName: 'Menuiserie Durand', workspaceAddress: '3 quai du Port, 34300 Agde', issuerName: 'Paul Durand',
    signature: 'f' * 64,
    buyerParty: const InvoiceParty(name: 'Claire Morel', street: '12 rue des Lilas', postalCode: '34120', city: 'Pézenas', country: 'FR', orderReference: 'BC-77', reference: 'Chantier Morel'),
  );
}

const _half = InvoiceBalance(totalCents: 15600, paidCents: 5600, creditedCents: 0, remainingCents: 10000);

/// The PDF of [invoice] as text, and every text of its preview, both by the app's own way to each.
Future<({String pdf, List<String> screen, AppLocalizations words})> _papers(WidgetTester tester, Invoice invoice,
    {bool window = false}) async {
  final workspace = Workspace(
    id: 'w1', name: 'Menuiserie Durand', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: '',
    defaultLocale: 'fr', environment: 'prod',
    featureFlags: {'invoicing': true, 'invoiceAddressWindow': window},
    invoiceLegal: const {'legal_form': 'EI'},
    paymentInstructions: const {'iban': 'FR7630006000011234567890189', 'bic': 'AGRIFRPP'},
  );
  final options = InvoicePdfFileOptions(
      reference: ActiveTaxReference.current, workspace: workspace, dueAt: invoice.dueOn, balance: _half);
  final locale = invoiceDocumentLocaleOf(invoice, country: 'FR', locale: 'fr', reference: ActiveTaxReference.current);
  Uint8List? bytes;
  List<String>? screen;
  late AppLocalizations words;
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(),
    child: MaterialApp(
      home: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () async {
            words = await l10nForLanguage('fr');
            if (!context.mounted) return;
            final report = invoiceLetter(ref, invoice, options,
                locale: locale, words: words, data: invoicePaperData(documentStringsIn(words, locale), invoice, options)).report;
            screen = _texts([...report.header, ...report.body, ...report.footer]);
            bytes = Uint8List.fromList((await buildInvoicePdfFile(context, invoice, options)).bytes);
          },
          child: const Text('go'),
        ),
      ),
    ),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.text('go'));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return (pdf: _bare(pdfPageLines(bytes!).join(' ')), screen: screen!, words: words);
}

/// The font the app prints with, in [weight].
pw.Font _font(String weight) =>
    pw.Font.ttf(File('assets/fonts/Roboto-$weight.ttf').readAsBytesSync().buffer.asByteData());

/// Six pieces quoted at 4.20 each with the tax in the price.
final _quoted = QuoteRevision(
  revision: 1, sent: true, draftVersion: 1, issuedOn: DateTime(2027, 1, 4), validUntil: DateTime(2027, 2, 3),
  buyerReference: 'Chantier Morel', purchaseOrder: 'BC-77', notes: '', totals: null, contentDigest: '', superseded: false,
  lines: const [
    StandaloneLine(description: 'Tasseau', quantity: '6', unitCode: 'piece', unitLabel: 'pc', unitPrice: '4.20', grossPrice: true),
  ],
  amounts: const [QuoteLineAmounts(netCents: 2389, taxCents: 131, grossCents: 2520, vatPercent: 5.5)],
  frozen: const [InvoiceLine(kind: 'service', label: 'Tasseau', quantity: 6, amountCents: 2520, vatPercent: 5.5)],
);

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  testWidgets('an invoice with VAT, an order number and a part payment says all of it', (tester) async {
    final paper = await _papers(tester, _sold());
    for (final said in [
      'Prix unit. HT', 'Total HT', 'Total TTC', // the columns and totals say which side of the tax they are on
      'Pose de parquet', '55,00 €', '110,00 €', 'Plinthes', '3,3333 €', '20,00 €',
      '130,00 €', '26,00 €', '156,00 €', 'Déjà réglé', '56,00 €', 'Restant dû', '100,00 €',
      '12 rue des Lilas', '34120', 'Pézenas', 'Votre commande BC-77', 'Votre référence Chantier Morel',
      'Échéance 3 févr. 2027', 'Livraison ou prestation : janvier 2027', 'IBAN FR7630006000011234567890189', 'BIC AGRIFRPP',
      'Menuiserie Durand EI',
    ]) {
      expect(paper.pdf, contains(_bare(said)), reason: said);
    }
    expect(paper.screen, contains('Menuiserie Durand EI'));
    for (final gone in ['Charges', "N° d'engagement", 'Service exécutant']) {
      expect(paper.pdf, isNot(contains(_bare(gone))), reason: gone);
    }
  });

  for (final (name, rate, window) in [
    ('with VAT', 20.0, false), ('without VAT', 0.0, false), ('in a window envelope', 20.0, true),
  ]) {
    testWidgets('the preview and the PDF say the same lines $name', (tester) async {
      final paper = await _papers(tester, _sold(rate: rate), window: window);
      for (final line in paper.screen.where((t) => t.trim().isNotEmpty)) {
        // the window holds the address alone, without the words above it
        if (window && line == paper.words.invoicePdfBilledTo) continue;
        for (final part in line.split('\n')) {
          expect(paper.pdf, contains(_bare(part)), reason: part);
        }
      }
      expect(_bare(paper.screen.join()), contains(_bare('Pézenas')));
      if (rate == 0) expect(paper.screen, isNot(contains(contains('HT'))));
    });
  }

  testWidgets('the annex of a detailed invoice writes its days in words', (tester) async {
    final paper = await _papers(tester, _sold().copyWith(detailed: true, detailLedger: const [
      InvoiceDetailEntry(on: '2027-01-02', category: 'service', label: 'Café', amountCents: 450),
    ]));
    expect(paper.pdf, contains(_bare('2 janv. 2027')));
    expect(paper.pdf, isNot(contains('2027-01-02')));
  });

  test('a caption wider than the place of the payment code breaks inside it', () async {
    final block = creditTransferCodeBlock(
      CreditTransferCode(name: 'Durand', iban: 'FR7630006000011234567890189', amountCents: 10000, remittance: 'F-1'), caption: 'Payer par virement : scannez ce code avec votre banque', amount: '100,00 €');
    final document = pw.Document(theme: pw.ThemeData.withFont(base: _font('Regular'), bold: _font('Bold')))
      ..addPage(pw.Page(build: (_) => pw.SizedBox(width: 110, child: block)));
    await document.save();
    final column = ((block as pw.Row).children.single as pw.Flexible).child as pw.Column;
    expect(column.children.map((w) => w.box!.width), everyElement(lessThanOrEqualTo(110)));
  });

  test('a quote states its prices before tax, the tax and the total, on the screen and in the PDF', () async {
    final words = lookupAppLocalizations(const Locale('fr'));
    final quote = CustomerQuote(
      id: 'q', subjectId: 'c', reference: 'D-9', status: QuoteStatus.sent, expired: false, revisions: [_quoted], decision: null, invoiceId: null);
    final report = renderReportBands(
      bands: defaultBandsForDoc('quote', words),
      data: {...quoteReportData(
        quote, _quoted,
        customer: (name: 'Claire Morel', address: '12 rue des Lilas\n34120 Pézenas'),
        format: quoteFormatsFor(language: 'fr', formatLocale: 'fr', currency: 'EUR'),
        issuedBy: '',
        letterhead: const {'workspace': 'Menuiserie Durand', 'workspace_address': '3 quai du Port', 'seller_legal_form': 'EI'},
      ), 'vat': const [{'rate': '5,5 %', 'net': '23,89 €', 'amount': '1,31 €'}]}, // as the server's own lines sum it
    )!;
    final pdf = _bare(pdfPageLines(await buildBandedLetterPdf(
      report: report, pageLabel: 'Page', documentTitle: 'D-9', baseFont: _font('Regular'), boldFont: _font('Bold'),
    )).join(' '));
    final screen = _texts([...report.header, ...report.body, ...report.footer]);
    for (final line in screen.expand((t) => t.split('\n')).where((t) => t.trim().isNotEmpty && !t.contains('€'))) {
      expect(pdf, contains(_bare(line)), reason: line);
    }
    final said = _bare(screen.join(' '));
    for (final text in [
      'Menuiserie Durand EI', 'Prix unit. HT', '3,9817 €', 'Total HT 23,89 €', 'TVA 5,5 % 1,31 €', 'Total TTC 25,20 €',
      'Pézenas', 'Votre commande BC-77', 'Votre référence Chantier Morel',
    ]) {
      expect(said, contains(_bare(text)), reason: text);
    }
  });
}
