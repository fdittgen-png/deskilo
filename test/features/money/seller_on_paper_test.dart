// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a document says of the business that issued it: a French business that
// gave its address in parts and only a SIREN is named with both on every kind
// of document, on an invoice issued today and on one issued before either was
// frozen with it.
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_print_people.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/domain/seller_address.dart';
import 'package:deskilo/features/money/domain/seller_identity.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart' show lineUnitDay;
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:liquify/liquify.dart';

import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

const _street = '4 avenue de Castelnau';
const _town = '34120 Pézenas';
const _siren = 'SIREN 732 829 320';

/// A small French business: its address in parts, no free text, no VAT number.
Workspace _business({bool layouts = false}) => Workspace(
  id: 'ws-1', name: 'Atelier du Marché', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'fr', environment: 'prod',
  street: _street, postalCode: '34120', city: 'Pézenas', legalId: '732829320',
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': layouts, 'letterStandard': false,
  },
);

/// An invoice of it; [frozen] freezes the seller, as the server does today.
Invoice _invoice({required bool frozen, InvoiceKind kind = InvoiceKind.full, String title = '2026-12'}) => Invoice(
  id: 'i1', workspaceId: 'ws-1', memberId: 'm1', number: 'F-2026-0007', issuedAt: DateTime.utc(2026, 12, 22),
  title: title, currency: 'EUR', totalCents: 84000, memberName: 'Ana Costa', memberAddress: '',
  workspaceName: 'Atelier du Marché', workspaceAddress: '', issuerName: 'flo34', signature: '',
  documentLanguage: 'fr', formatLocale: 'fr_FR', kind: kind,
  sellerParty: frozen
      ? const InvoiceParty(
          name: 'Atelier du Marché', street: _street, postalCode: '34120', city: 'Pézenas',
          country: 'FR', legalId: '732829320',
        )
      : null,
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Bureau', amountCents: 84000)],
);

/// The text of [invoice]'s PDF through the app's own document path.
Future<String> _print(WidgetTester tester, Invoice invoice, InvoicePdfTemplate template, {bool layouts = false}) async {
  Uint8List? bytes;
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
              workspace: _business(layouts: layouts),
              template: template,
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

/// The placeholders of [invoice] in English or [language].
Map<String, Object?> _data(Invoice invoice, {InvoicePrintPeople people = const InvoicePrintPeople(), String language = 'en'}) =>
    {...invoiceReportData(
      reportStringsOf(lookupAppLocalizations(Locale(language)), dateLocale: language, formatLocale: null),
      invoice,
      proforma: false,
      copy: false,
      workspace: _business(),
      reference: ActiveTaxReference.current,
    ), ...people.data};

void main() {
  setUpAll(initializeDateFormatting);
  final fr = lookupAppLocalizations(const Locale('fr'));
  final designs = {
    'the plain sheet': InvoicePdfTemplate.empty,
    'the shipped bands': defaultInvoiceTemplate(fr),
    'the letter': InvoicePdfTemplate(layouts: {'invoice': defaultLetterLayoutXml('invoice', const LetterStrings())}),
  };

  for (final MapEntry(key: name, value: design) in designs.entries) {
    testWidgets('$name names the seller with street, town and SIREN, on a new and an old invoice of every kind', (tester) async {
      for (final kind in InvoiceKind.values) {
        for (final frozen in [true, false]) {
          final text = await _print(tester, _invoice(frozen: frozen, kind: kind), design, layouts: name == 'the letter');
          for (final part in [_street, _town, _siren]) {
            expect(text, contains(part), reason: '$name, $kind, frozen seller: $frozen');
          }
          expect(text, isNot(contains('flo34')), reason: 'an app name is not a stated name');
          expect(text, isNot(contains('€ EUR')), reason: 'the currency is said once');
        }
      }
    });
  }

  test('the documents of a sale and the statements carry the same letterhead', () {
    final letterhead = sellerLetterhead(_business());
    for (final kind in ['quote', 'order', 'purchase_order', 'delivery_note', 'customer_statement', 'customer_statement_period']) {
      final text = Template.parse(defaultBandsForDoc(kind, fr).header, data: {...sampleReportData(fr), ...letterhead}).render();
      for (final part in [_street, _town, _siren]) {
        expect(text, contains(part), reason: kind);
      }
    }
  });

  test('the address: the frozen seller, else the parts, else the old text; a reprint keeps its own', () {
    final moved = _business().copyWith(street: '1 rue Neuve');
    expect(sellerAddressOf(workspace: moved, seller: _invoice(frozen: true).sellerParty), '$_street, $_town');
    expect(sellerAddressOf(workspace: moved), '1 rue Neuve, $_town');
    expect(sellerAddressOf(workspace: moved, frozenText: '$_street, $_town'), '$_street, $_town');
    expect(sellerAddressOf(workspace: moved.copyWith(street: '', address: 'ancienne adresse')), 'ancienne adresse');
    expect(sellerAddressOf(), isEmpty);
  });

  test('the registration: as stated, else the number under the name of its country', () {
    expect(sellerRegistrationOf('FR', stated: 'RCS Béziers 732 829 320', legalId: '732829320'), 'RCS Béziers 732 829 320');
    expect(sellerRegistrationOf('FR', stated: '', legalId: '732829320'), _siren);
    expect(sellerRegistrationOf('FR', stated: '', legalId: ''), isEmpty);
  });

  test('the issuer is the stated name or nothing; the member number is for members', () {
    final invoice = _invoice(frozen: true);
    expect(_data(invoice)['issued_by'], isEmpty);
    expect(_data(invoice, people: const InvoicePrintPeople(issuedBy: 'Florence Roux'))['issued_by'], 'Florence Roux');
    expect(_data(invoice, people: const InvoicePrintPeople(customerIsMember: false))['client_member_number'], isEmpty);
  });

  test("a sale's day reads as a day, in the document's language", () {
    final sale = _invoice(frozen: true, title: '2026-12-22');
    expect(_data(sale, language: 'fr')['period'], 'le 22 déc. 2026');
    expect(_data(_invoice(frozen: true))['period'], isNot(contains('le ')));
    final strings = reportStringsOf(lookupAppLocalizations(const Locale('en')), formatLocale: null);
    expect(strings.onDate('22 Dec 2026'), 'on 22 Dec 2026');
  });

  test('a quantity prints its unit in the plural', () {
    final strings = reportStringsOf(lookupAppLocalizations(const Locale('en')), formatLocale: null);
    expect(strings.unitQuantity(lineUnitDay, 3), '3 days');
    expect(strings.unitQuantity(lineUnitDay, 1), '1 day');
  });
}
