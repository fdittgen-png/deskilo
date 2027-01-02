// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit invoice and the final invoice on paper, by every way an invoice prints: the letter of the standard, the
// shipped bands in each style, the plain sheet, and a design of the business's own that asks for the field.
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/report_defaults_invoice.dart';
import 'package:deskilo/features/money/presentation/report_preset_style.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

/// The words of the English app.
final _en = lookupAppLocalizations(const Locale('en'));

/// The shipped bands of [style] as a business's template.
InvoicePdfTemplate _bands(ReportPresetStyle style) {
  final bands = invoicePresetBands(_en, style);
  return InvoicePdfTemplate(header: bands.header, body: bands.body, footer: bands.footer);
}

/// Every way an invoice prints: the template, and whether the business has the letter standard on.
final _ways = <String, (InvoicePdfTemplate, bool)>{
  'the letter of the standard': (InvoicePdfTemplate.empty, true),
  'the plain sheet': (InvoicePdfTemplate.empty, false),
  for (final style in ReportPresetStyle.values) 'the ${style.name} bands': (_bands(style), false),
};

/// The text of the PDF of [invoice] through the app's own document path.
Future<String> _print(
  WidgetTester tester,
  Invoice invoice,
  (InvoicePdfTemplate, bool) way, {
  String language = 'en',
}) async {
  Uint8List? bytes;
  final workspace = Workspace(
    id: 'w1', name: 'Test Business', countryCode: 'FR', currencyCode: 'EUR',
    timezone: 'Europe/Paris', inviteCode: '', defaultLocale: language, environment: 'prod',
    featureFlags: {
      'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
      'reportLayouts': true, 'letterStandard': way.$2,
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
            InvoicePdfFileOptions(
              reference: ActiveTaxReference.current,
              workspace: workspace,
              template: way.$1,
            ),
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
  return pdfPageLines(bytes!).join(' ').replaceAll(RegExp(r'\s+'), ' ');
}

/// The title in front of the number, whatever the case the design gives it.
Matcher _titled(String title, Invoice invoice) =>
    contains(RegExp('${RegExp.escape(title)} ${invoice.number}', caseSensitive: false));

void main() {
  setUpAll(initializeDateFormatting);

  for (final MapEntry(key: name, value: way) in _ways.entries) {
    group(name, () {
      testWidgets('titles a deposit invoice', (tester) async {
        final invoice = depositInvoice(oneRateDeposit);
        final text = await _print(tester, invoice, way);
        expect(text, _titled('Deposit invoice', invoice));
        expect(text, contains('1,121.04'));
      });

      testWidgets('prints the deduction under the lines of the final invoice, and what is left', (tester) async {
        final invoice = finalInvoice(oneRateGoods, oneRateDeposit);
        final text = await _print(tester, invoice, way);
        expect(text, _titled('Final invoice', invoice));
        expect(text.indexOf('Less deposit invoice no. INV-2026-0001'), greaterThan(text.indexOf('Oak table 1')));
        // the shipped bands state every line before tax, the letter and a design of its own with it
        expect(text, contains(RegExp('[-−–]€?(1,121.04|934.20)')));
        expect(text, contains('2,615.76'));
      });

      testWidgets('titles the credit note of either a credit note, also at a total of zero', (tester) async {
        for (final original in [depositInvoice(oneRateDeposit), finalInvoice(oneRateDeposit, oneRateDeposit)]) {
          final credit = creditNoteOf(original);
          expect(await _print(tester, credit, way), _titled('Credit note', credit));
        }
      });

      testWidgets('leaves the title of an invoice without the role alone', (tester) async {
        final plain = depositDocument('p', 'INV-2026-0003', [depositLine('l', 'Deposit: appointment', oneRateDeposit.single)]);
        final text = await _print(tester, plain, way);
        expect(text, _titled('Invoice', plain));
        expect(text, isNot(_titled('Deposit invoice', plain)));
      });
    });
  }

  for (final (language, title) in [
    ('fr', "Facture d'acompte"),
    ('de', 'Anzahlungsrechnung'),
    ('es', 'Factura de anticipo'),
    ('it', 'Fattura di acconto'),
  ]) {
    testWidgets('the letter and the sheet say it in $language', (tester) async {
      for (final way in [_ways['the letter of the standard']!, _ways['the plain sheet']!]) {
        final invoice = depositInvoice(oneRateDeposit);
        final text = await _print(tester, invoice, way, language: language);
        expect(text.replaceAll('’', "'"), _titled(title, invoice));
      }
    });
  }

  for (final (language, title, received) in [
    ('en', 'Final invoice', 'Payment received on Nov 27, 2026'),
    ('fr', 'Facture finale', 'Paiement reçu le 27 nov. 2026'),
    ('de', 'Schlussrechnung', 'Zahlung erhalten am 27. Nov. 2026'),
    ('es', 'Factura final', 'Pago recibido el 27 nov 2026'),
    ('it', 'Fattura finale', 'Pagamento ricevuto il 27 nov 2026'),
  ]) {
    testWidgets('the final invoice has its name in $language, and a deposit invoice the day its money came in', (tester) async {
      for (final way in [_ways['the letter of the standard']!, _ways['the plain sheet']!]) {
        final last = finalInvoice(oneRateGoods, oneRateDeposit);
        expect(await _print(tester, last, way, language: language), _titled(title, last));
        final made = depositInvoice(oneRateDeposit, receivedOn: '2026-11-27');
        expect(await _print(tester, made, way, language: language), contains(received));
        // asked first, it knows no such day
        expect(await _print(tester, depositInvoice(oneRateDeposit), way, language: language), isNot(contains(received.split(' 2').first)));
      }
    });
  }

  testWidgets("a design of the business's own asks for the field", (tester) async {
    const way = (InvoicePdfTemplate(body: '# {% if deposit_invoice %}ASKED{% else %}ORDINARY{% endif %} {{ number }}'), false);
    expect(await _print(tester, depositInvoice(oneRateDeposit), way), contains('ASKED INV-2026-0001'));
    expect(await _print(tester, finalInvoice(oneRateGoods, oneRateDeposit), way), contains('ORDINARY INV-2026-0002'));
  });
}
