// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reprint of a document names the tax rules its legal snapshot froze, in
// the built-in sheet, the shipped bands and the letter layout; the original
// and a document without the key print byte for byte what they printed before.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/frozen_tax_rules.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

const _issuing = 'Rules for issuing invoices (Canada): first version, read on Aug 4, 2026';
const _rate = 'Breakdown of the 14.975% tax rate (Canada): version from Mar 1, 2026, read on Jul 31, 2026';

/// The loop every shipped design gained for the rules, in its two forms.
final _loop = RegExp(r'\s*\{% for rule in tax_rules %\}[\s\S]*?\{% endfor %\}');

/// The three ways an invoice prints; the designs are the shipped ones, named
/// so that a test can print them without the loop as well.
final _designs = <String, InvoicePdfTemplate>{
  'the built-in sheet': InvoicePdfTemplate.empty,
  'the shipped bands': defaultInvoiceTemplate(AppLocalizationsEn()),
  'the letter layout': InvoicePdfTemplate(
    layouts: {'invoice': defaultLetterLayoutXml('invoice', const LetterStrings())},
  ),
};

/// [design] as it was shipped before it knew the rules.
InvoicePdfTemplate _before(InvoicePdfTemplate design) => InvoicePdfTemplate(
  header: design.header,
  body: design.body.replaceAll(_loop, ''),
  footer: design.footer,
  layouts: {for (final e in design.layouts.entries) e.key: e.value.replaceAll(_loop, '')},
);

/// The PDF of [invoice] through the app's own document path.
Future<Uint8List> _print(
  WidgetTester tester,
  Invoice invoice,
  InvoicePdfTemplate template, {
  bool copy = true,
  bool proforma = false,
}) async {
  Uint8List? bytes;
  const workspace = Workspace(
    id: 'ws-1', name: 'Test Space', countryCode: 'CA', currencyCode: 'CAD',
    timezone: 'America/Toronto', inviteCode: '', defaultLocale: 'en',
    environment: 'prod',
    featureFlags: {
      'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
      'reportLayouts': true, 'letterStandard': false,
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
            invoice,
            InvoicePdfFileOptions(
              reference: ActiveTaxReference.current,
              workspace: workspace,
              template: template,
              copy: copy,
              proforma: proforma,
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
  return bytes!;
}

/// Every byte of [pdf] but the moment of printing: the writer stamps the
/// clock and a file id drawn from it, so two prints a second apart differ there.
String _unstamped(Uint8List pdf) => latin1
    .decode(pdf)
    .replaceAll(RegExp(r'/ID\s*\[[^\]]*\]'), '')
    .replaceAll(RegExp(r'/(CreationDate|ModDate)\s*\([^)]*\)'), '');

String _text(Uint8List pdf) => pdfPageLines(pdf).join(' ').replaceAll(RegExp(r'\s+'), ' ');

void main() {
  setUpAll(initializeDateFormatting);

  test('the shipped designs hold the loop this test takes out', () {
    expect(_designs['the shipped bands']!.body, contains(_loop));
    expect(_designs['the letter layout']!.layouts['invoice'], contains(_loop));
  });

  for (final MapEntry(key: name, value: design) in _designs.entries) {
    group(name, () {
      testWidgets('the reprint of an invoice names its rules', (tester) async {
        final text = _text(await _print(tester, taxRuledInvoice(invoiceTaxRules), design));
        expect(text, contains(_issuing));
        expect(text, contains(_rate));
        // Small print under the amounts, never above them.
        expect(text.indexOf(_issuing), greaterThan(text.indexOf('Desk')));
        expect(text.indexOf(_rate), greaterThan(text.indexOf(_issuing)));
      });

      testWidgets('the reprint of a credit note names the rules of the invoice it corrects', (tester) async {
        final text = _text(await _print(tester, taxRuledInvoice(creditTaxRules, creditOf: 'invoice-1'), design));
        expect(text, contains('$_rate, the tax point of the corrected invoice'));
        expect(text, isNot(contains('Rules for issuing invoices')));
      });

      testWidgets('without the key the reprint is byte-identical', (tester) async {
        final older = taxRuledInvoice(null);
        final reprint = _unstamped(await _print(tester, older, design));
        expect(reprint, _unstamped(await _print(tester, older, _before(design))));
        // A key that names nothing readable prints as no key at all.
        final odd = taxRuledInvoice(const {'gate': 3, 'components': 'x'});
        expect(_unstamped(await _print(tester, odd, design)), reprint);
      });

      testWidgets('the original and a proforma are unchanged', (tester) async {
        final ruled = taxRuledInvoice(invoiceTaxRules);
        final older = taxRuledInvoice(null);
        expect(_unstamped(await _print(tester, ruled, design, copy: false)),
            _unstamped(await _print(tester, older, design, copy: false)));
        expect(_unstamped(await _print(tester, ruled, design, proforma: true)),
            _unstamped(await _print(tester, older, design, proforma: true)));
      });
    });
  }
}
