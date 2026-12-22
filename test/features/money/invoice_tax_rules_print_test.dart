// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax rules a legal snapshot froze, on paper: a business prints them by
// putting the `tax_rules` placeholder in its own design, and no shipped print
// changes by a byte because a document carries them.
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

/// The three ways an invoice prints before a business designs its own.
final _shipped = <String, InvoicePdfTemplate>{
  'the built-in sheet': InvoicePdfTemplate.empty,
  'the shipped bands': defaultInvoiceTemplate(AppLocalizationsEn()),
  'the letter layout': InvoicePdfTemplate(
    layouts: {'invoice': defaultLetterLayoutXml('invoice', const LetterStrings())},
  ),
};

/// The two ways a business puts the rules in its own design: bands it wrote,
/// and the letter with the loop added above its heading.
final _own = <String, InvoicePdfTemplate>{
  'its own bands': const InvoicePdfTemplate(
    body: '# {{ number }}\n{% for rule in tax_rules %}\n> {{ rule.line }}\n{% endfor %}\nEnd',
  ),
  'its own layout': InvoicePdfTemplate(
    layouts: {
      'invoice': defaultLetterLayoutXml('invoice', const LetterStrings()).replaceFirst(
        '<text style="heading">',
        '{% for rule in tax_rules %}<text>{{ rule.line }}</text>{% endfor %}<text>End</text><text style="heading">',
      ),
    },
  ),
};

/// The PDF of [invoice] through the app's own document path.
Future<Uint8List> _print(
  WidgetTester tester,
  Invoice invoice,
  InvoicePdfTemplate template, {
  bool copy = true,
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

  for (final MapEntry(key: name, value: design) in _shipped.entries) {
    testWidgets('$name prints the same bytes with the key and without', (tester) async {
      for (final copy in [true, false]) {
        final without = _unstamped(await _print(tester, taxRuledInvoice(null), design, copy: copy));
        expect(_unstamped(await _print(tester, taxRuledInvoice(invoiceTaxRules), design, copy: copy)), without);
        expect(_unstamped(await _print(tester, taxRuledInvoice('x'), design, copy: copy)), without);
      }
    });
  }

  for (final MapEntry(key: name, value: design) in _own.entries) {
    group(name, () {
      testWidgets('an invoice prints its rules in its own language', (tester) async {
        final english = _text(await _print(tester, taxRuledInvoice(invoiceTaxRules), design));
        expect(english, contains('Invoicing rules for Canada, first version, read on Aug 4, 2026'));
        expect(english, contains('Rate 14.975% for Canada, version from Mar 1, 2026, read on Jul 31, 2026'));
        final french = _text(await _print(tester, taxRuledInvoice(invoiceTaxRules, language: 'fr'), design));
        expect(french, contains('Règles de facturation (Canada), première version, lue au 4 août 2026'));
      });

      testWidgets('a credit note prints the rules of the invoice it corrects', (tester) async {
        final text = _text(await _print(tester, taxRuledInvoice(creditTaxRules, creditOf: 'invoice-1'), design));
        expect(text, contains('read on Jul 31, 2026, the tax point of the corrected invoice'));
        expect(text, isNot(contains('Invoicing rules')));
      });

      testWidgets('without the key the placeholder prints nothing', (tester) async {
        final text = _text(await _print(tester, taxRuledInvoice(null), design));
        expect(text, allOf(contains('INV-2026-0001'), contains('End')));
        expect(text, allOf(isNot(contains('read on')), isNot(contains('rule'))));
      });
    });
  }
}
