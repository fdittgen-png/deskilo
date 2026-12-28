// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term on paper: one line with the code and the place as they were entered, on the quote, on the order made
// from it and on the invoice of that order, by every way each of them prints. A document without a term has no such line.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_data_marks.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/order_print.dart';
import 'package:deskilo/features/money/presentation/quote_print.dart';
import 'package:deskilo/features/money/presentation/report_defaults_invoice.dart';
import 'package:deskilo/features/money/presentation/report_defaults_trading.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/features/money/presentation/report_preset_style.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';
import '../../helpers/business_letters.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

const _ws = 'ws-1';

/// A place of the 80 characters the server takes at most, with signs a template or a layout could stumble over.
const _longPlace = 'Lyon-Gerland, porte B & C <quai 7> | 2e étage, bâtiment "Rhône" 100 %, côté cour';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

/// The words of the app in [language].
AppLocalizations _wordsIn(String language) => lookupAppLocalizations(Locale(language));

/// The text of a PDF in one line, its line breaks and doubled blanks taken out.
String _textOf(List<int> bytes) =>
    pdfPageLines(Uint8List.fromList(bytes)).join(' ').replaceAll(RegExp(r'\s+'), ' ');

/// The shipped bands of [style] as a business's own template.
InvoicePdfTemplate _bands(ReportPresetStyle style) {
  final bands = invoicePresetBands(_wordsIn('en'), style);
  return InvoicePdfTemplate(header: bands.header, body: bands.body, footer: bands.footer);
}

/// Every way an invoice prints: the template, and whether the business has the letter standard on.
final _ways = <String, (InvoicePdfTemplate, bool)>{
  'the letter of the standard': (InvoicePdfTemplate.empty, true),
  'the plain sheet': (InvoicePdfTemplate.empty, false),
  for (final style in ReportPresetStyle.values) 'the ${style.name} bands': (_bands(style), false),
  'a design of the business': (
    const InvoicePdfTemplate(header: '# {{ number }}', body: 'Incoterm {{ delivery_term }}'),
    false,
  ),
};

/// The text of [invoice] printed in one of the [_ways], through the app's own document path.
Future<String> _print(WidgetTester tester, Invoice invoice, (InvoicePdfTemplate, bool) way, {String language = 'en'}) async {
  Uint8List? bytes;
  final workspace = Workspace(
    id: 'w1', name: 'Test Business', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: '',
    defaultLocale: language, environment: 'prod',
    featureFlags: {
      'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true, 'reportLayouts': true,
      'letterStandard': way.$2,
    },
  );
  await tester.pumpWidget(MaterialApp(
    locale: Locale(language),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('go'),
        onPressed: () async {
          final pdf = await buildInvoicePdfFile(
            context,
            invoice,
            InvoicePdfFileOptions(reference: ActiveTaxReference.current, workspace: workspace, template: way.$1),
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
  return _textOf(bytes!);
}

/// The Demo's business, which delivers goods, with a customer: what it offers, sells and invoices there.
class _Business {
  _Business() {
    fixture.stores.home.billingCustomers.seed(
      _ws,
      const BillingParty(
        subjectId: 'c-quai',
        revision: 1,
        draft: BillingPartyDraft(company: 'Quai Nord', street: '1 quai', city: 'Pezenas', countryCode: 'FR'),
      ),
    );
  }

  final fixture = DemoFixture.build();
  late final quotes = fixture.stores.home.customerQuotes;
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Switches the deliveries of goods on.
  Future<void> deliver() => fixture.workspaces.setFeatureFlags(_ws, {
    for (final MapEntry(:key, :value) in fixture.workspaces.workspaces.firstWhere((w) => w.id == _ws).featureFlags.entries)
      if (value is bool) key: value,
    WorkspaceFeature.goodsDelivery.dbKey: true,
  });

  /// A sent and accepted quote for mugs that names [term], or none.
  Future<CustomerQuote> quote(Map<String, Object?>? term) async {
    final saved = await quotes.saveDraft(
      _ws,
      input: QuoteDraftInput(
        subjectId: 'c-quai',
        lines: const [_mugs],
        issuedOn: DateUtils.dateOnly(fixture.seededAt),
        header: QuoteHeader(handover: DocumentHandover.of({'delivery_mode': 'delivered', 'delivery_term': ?term})),
      ),
    );
    await quotes.send(_ws, saved.quoteId, revision: saved.revision, version: saved.version);
    await quotes.recordDecision(
      _ws,
      saved.quoteId,
      QuoteDecisionInput(accepted: true, revision: saved.revision, decidedOn: DateUtils.dateOnly(fixture.seededAt), source: 'email'),
    );
    return quotes.quote(_ws, saved.quoteId);
  }

  /// The confirmed order made from [quote].
  Future<CustomerOrder> orderOf(CustomerQuote quote) async {
    final made = await orders.fromQuote(_ws, quote.id);
    final draft = await orders.orderById(_ws, made.orderId);
    if (draft.draft case final revision?) {
      await orders.confirm(_ws, draft.id, revision: revision.revision, version: revision.draftVersion);
    }
    return orders.orderById(_ws, made.orderId);
  }

  /// The invoice of [order].
  Future<Invoice> invoiceOf(CustomerOrder order) async {
    fixture.space(DemoSpaceKey.home).money.standaloneInvoiceCommands
      ..goodsOnDelivery = (() => true)
      ..goods ??= DemoStockLedger(_ws, DemoStockConfigCommands(_ws), null, null, DemoUnitConversions());
    final prep = await orders.prepareInvoice(_ws, order.id, serviceDate: fixture.seededAt, dueOn: fixture.seededAt);
    expect(prep.missing, isEmpty);
    final made = await orders.invoice(_ws, order.id, draftRevision: prep.draftRevision, requestId: order.id);
    return fixture.space(DemoSpaceKey.home).money.invoices.firstWhere((i) => i.id == made.invoiceId);
  }
}

/// The text of the file that the sheet with keys of [prefix] shares, opened as its page opens it; [standard] switches the
/// standard letter on, without it the shipped bands print.
Future<String> _paper(
  WidgetTester tester,
  String prefix,
  Future<void> Function(BuildContext context, WidgetRef ref) open, {
  required bool standard,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  final (:context, :ref, :shared) = await pumpLetterBusiness(tester, standard: standard);
  if (!context.mounted) throw StateError('the page is gone');
  open(context, ref).ignore();
  // what it reads is answered over several turns, none of which asks for a frame
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.tap(find.byKey(ValueKey('$prefix-share')));
  await untilRealAndPumped(tester, () => shared.isNotEmpty, what: 'the file of $prefix');
  await tester.pumpAndSettle();
  return _textOf(shared.single.bytes);
}

/// The words the bands and the letter of a document of [kind] print in [language], of a document with [data].
Future<List<String>> _bothWays(String kind, Map<String, Object?> data, String language) async {
  final words = _wordsIn(language);
  final report = renderReportBands(bands: tradingDocumentBands(kind, words), data: data)!;
  final letter = await tryLayoutPdf(
    layoutXml: resolveLayoutXmlFor(template: InvoicePdfTemplate.empty, kindId: kind, letterStandard: true, l10n: words)!,
    data: data,
    what: kind,
    print: LayoutPrint(documentTitle: kind, pageLabel: words.invoicePdfPage),
    font: (asset) async => pw.Font.ttf(ByteData.sublistView(File(asset).readAsBytesSync())),
  );
  return [
    [for (final block in report.header) if (block is ReportMuted) block.text].join(' '),
    _textOf(letter!),
  ];
}

void main() {
  setUpAll(initializeDateFormatting);

  testWidgets('a quote with DAP Lyon prints DAP Lyon, also on its order and its invoice', (tester) async {
    final business = _Business();
    await business.deliver();
    for (final (term, printed) in [
      (const {'code': 'DAP', 'place': 'Lyon'}, contains('DAP Lyon')),
      (null, isNot(contains('DAP'))),
    ]) {
      final quote = await business.quote(term);
      final order = await business.orderOf(quote);
      final invoice = await business.invoiceOf(order);
      for (final standard in [true, false]) {
        final quoted = await _paper(tester, 'quote-print', standard: standard,
            (context, ref) => QuotePrint(context, ref).show(workspaceId: _ws, quote: quote));
        expect(quoted, printed, reason: 'the quote, standard letter: $standard');
        final ordered = await _paper(tester, 'order-print', standard: standard,
            (context, ref) => OrderPrint(context, ref).show(workspaceId: _ws, order: order));
        expect(ordered, printed, reason: 'the order, standard letter: $standard');
      }
      for (final MapEntry(key: name, value: way) in _ways.entries) {
        expect(await _print(tester, invoice, way), printed, reason: 'the invoice, $name');
      }
    }
  });

  for (final MapEntry(key: name, value: way) in _ways.entries) {
    testWidgets('$name prints a place of 80 characters as entered, and no term on a credit note', (tester) async {
      expect(_longPlace.length, 80);
      final invoice = finalInvoice(oneRateGoods, oneRateDeposit).copyWith(deliveryTerm: 'DAP $_longPlace');
      expect(await _print(tester, invoice, way), contains('DAP $_longPlace'));
      // the server gives a credit note no term, so its paper has no line for one
      expect(await _print(tester, creditNoteOf(invoice), way), isNot(anyOf(contains('DAP'), contains('Delivery term'))));
    });
  }

  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('the line names the delivery term in $language', (tester) async {
      final line = _wordsIn(language).handoverTermLine('DAP $_longPlace').replaceAll(RegExp(r'\s+'), ' ');
      final data = deliveryTermData(
        DocumentHandover.of(const {'delivery_term': {'code': 'DAP', 'place': _longPlace}}),
        const [_mugs],
      );
      for (final kind in ['quote', 'order']) {
        for (final text in (await tester.runAsync(() => _bothWays(kind, data, language)))!) {
          expect(text.replaceAll(RegExp(r'\s+'), ' '), contains(line), reason: kind);
        }
      }
      final invoice = finalInvoice(oneRateGoods, oneRateDeposit).copyWith(deliveryTerm: 'DAP $_longPlace');
      for (final way in [_ways['the letter of the standard']!, _ways['the plain sheet']!]) {
        expect(await _print(tester, invoice, way, language: language), contains(line));
      }
    });
  }

  test('a document without a term, or without goods, keeps its data as it was', () {
    const service = StandaloneLine(
      description: 'Consulting', quantity: '1', unitCode: 'hour', unitLabel: 'h', unEceCode: 'HUR', unitPrice: '80',
    );
    final named = DocumentHandover.of(const {'delivery_term': {'code': 'DAP', 'place': 'Lyon'}});
    expect(deliveryTermData(named, const [_mugs]), {'delivery_term': 'DAP Lyon'});
    expect(deliveryTermData(named, const [service]), isEmpty);
    expect(deliveryTermData(const DocumentHandover(), const [_mugs]), isEmpty);
  });
}
