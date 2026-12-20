// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5121 -- the recipients no other test prints: an English-speaking Canadian
// with a single-part name, reached at a post office box; a foreign recipient
// with nothing but a postal box, a name written with a combining accent and a
// postal code that begins with a zero; and one written in Greek letters. The
// invoice of an Ontario business, frozen
// in English with Canada's conventions, printed on Letter by the app's own
// document path (an app shown in Italian), in both engines. Every line of the
// recipient's block reaches the envelope's window whole, its leading zeroes,
// accents and letters kept; the amounts are written the Canadian English
// way, never the Canadian French one.
import 'dart:typed_data';

import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_client_block.dart';
import 'package:deskilo/features/money/presentation/invoice_document_locale.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:deskilo_document_pdf/pdf_text.dart' show pdfText;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pdf_geometry.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

/// An English-speaking Canadian with a single-part name, reached at a post
/// office box.
const _canadian = InvoiceParty(
  name: 'Zoë',
  person: 'Zoë',
  street: 'PO Box 0472, Station A',
  city: 'Toronto',
  postalCode: 'M5W 1E6',
  subdivision: 'ON',
  country: 'CA',
);

/// A foreign recipient with nothing but a postal box, its accent written as
/// a combining mark (U+0301).
const _postalOnly = InvoiceParty(
  name: 'Re\u0301sidence Rose\u0301e',
  company: 'Re\u0301sidence Rose\u0301e',
  street: 'BP 12',
  city: 'Bourg-en-Bresse',
  postalCode: '01000',
  country: 'FR',
);

/// A recipient written in Greek letters, at a post office box.
const _greek = InvoiceParty(
  name: 'Αθηνά Παπαδοπούλου',
  person: 'Αθηνά Παπαδοπούλου',
  street: 'Τ.Θ. 1042',
  city: 'Θεσσαλονίκη',
  postalCode: '546 25',
  country: 'GR',
);

Workspace _business({required bool positioned}) => Workspace(
  id: 'ws-ca',
  name: 'Maple Desks',
  countryCode: 'CA',
  currencyCode: 'CAD',
  timezone: 'America/Toronto',
  inviteCode: '',
  defaultLocale: 'en',
  environment: 'prod',
  featureFlags: {
    'invoicePdfTemplate': true,
    'reportDesigner': true,
    'invoicing': true,
    'reportLayouts': positioned,
    'letterStandard': positioned,
    'invoiceAddressWindow': true,
  },
);

/// The words of the document: English, in Canada's conventions.
final _words = documentStringsOf((language: 'en', formatLocale: 'en_CA'));

/// The invoice to [buyer] as issued: the frozen party, and the flat postal
/// block beside it that the server writes with the same renderer.
Invoice _invoice(InvoiceParty buyer) {
  final party = _issued(buyer, '');
  return _issued(buyer, clientAddressOf(party, 'CA', _words));
}

Invoice _issued(InvoiceParty buyer, String address) => Invoice(
  id: 'i-ca',
  workspaceId: 'ws-ca',
  memberId: 'm1',
  number: 'INV-2026-0007',
  issuedAt: DateTime.utc(2026, 9, 4),
  title: '2026-08',
  currency: 'CAD',
  memberName: buyer.name,
  memberAddress: address,
  workspaceName: 'Maple Desks',
  workspaceAddress: '100 King Street West\nToronto ON  M5X 1A9',
  issuerName: 'Flo',
  signature: 'a' * 64,
  totalCents: 123456,
  paper: Paper.letter.wire,
  documentLanguage: 'en',
  formatLocale: 'en_CA',
  buyerParty: buyer,
  lines: const [
    InvoiceLine(kind: 'adjustment', label: 'Desk, month', amountCents: 123456),
  ],
);

/// The invoice as the app prints it, from an app shown in Italian.
Future<Uint8List> _print(
  WidgetTester tester,
  Invoice invoice, {
  required bool positioned,
}) async {
  Uint8List? bytes;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('it'),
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
                workspace: _business(positioned: positioned),
              ),
            );
            bytes = Uint8List.fromList(pdf.bytes);
          },
          child: const Text('go'),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('go')));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return bytes!;
}

/// A space of any width is a space.
String _plain(String text) => text
    .replaceAll(RegExp('[\u00a0\u202f]'), ' ')
    .replaceAll(RegExp(' +'), ' ');

/// The lines of the first page: consecutive runs on one baseline, with
/// where each line starts.
List<({double x, double y, String text})> _page1(Uint8List bytes) {
  final runs = [
    for (final (page, texts) in pdfPageTexts(bytes).indexed)
      for (final text in texts) (page: page + 1, text: text),
  ];
  final at = textPositions(bytes, paper: Paper.letter);
  expect(runs.length, at.length, reason: 'one position per text run');
  final lines = <({double x, double y, String text})>[];
  for (var i = 0; i < runs.length; i++) {
    if (at[i].page != 1) continue;
    final last = lines.isEmpty ? null : lines.last;
    if (last != null && (last.y - at[i].yMm).abs() < 0.5) {
      lines[lines.length - 1] = (
        x: last.x,
        y: last.y,
        text: '${last.text} ${runs[i].text}',
      );
    } else {
      lines.add((x: at[i].xMm, y: at[i].yMm, text: runs[i].text));
    }
  }
  return [for (final l in lines) (x: l.x, y: l.y, text: _plain(l.text))];
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final field = AddressWindow.left.fieldOn(Paper.letter);

  for (final positioned in const [false, true]) {
    final engine = positioned ? 'positioned' : 'banded';
    for (final (who, buyer) in [
      ('an English-speaking Canadian at a post office box', _canadian),
      ('a foreign recipient with only a postal box', _postalOnly),
      ('a recipient written in Greek letters', _greek),
    ]) {
      testWidgets('$who, $engine, on Letter', (tester) async {
        final invoice = _invoice(buyer);
        final bytes = await _print(tester, invoice, positioned: positioned);
        final page = _page1(bytes);
        final texts = page.map((l) => l.text).toList();

        // The recipient's block as the document lays it out for Canada.
        final block = [
          for (final line in clientAddressOf(invoice, 'CA', _words).split('\n'))
            if (line.trim().isNotEmpty) _plain(line.trim()),
        ];
        expect(block, contains(contains(buyer.postalCode)));
        for (final typed in [buyer.name, ...block]) {
          // The PDF composes what it prints (a decomposed "e" + U+0301 comes
          // out as the font's "é"), so the line is looked for in the same
          // composed form; the fixture keeps the decomposed input on purpose.
          final line = pdfText(typed);
          expect(line.trim(), isNotEmpty);
          final printed = page.where((l) => l.text.contains(line)).toList();
          expect(printed, isNotEmpty, reason: '"$line" whole in $texts');
          expect(
            printed.any(
              (l) =>
                  l.y >= field.topMm - 0.5 &&
                  l.y <= field.bottomMm &&
                  l.x >= field.leftMm - 0.5 &&
                  l.x <= field.rightMm,
            ),
            isTrue,
            reason: '"$line" in the envelope window: $printed',
          );
        }
        if (buyer.country != 'CA') {
          expect(
            block.last,
            equalsIgnoringCase(_words.countryName(buyer.country)),
            reason: 'a recipient abroad is named in the document\'s language',
          );
        }

        // Canadian English, whoever prints it.
        expect(texts, contains(contains(_plain(en.invoicePdfIssuedOn))));
        final cad = documentMoneyFormat('CAD', locale: 'en_CA');
        final frCa = documentMoneyFormat('CAD', locale: 'fr_CA');
        expect(
          texts.where((t) => t.contains(_plain(cad.formatMinor(123456)))),
          isNotEmpty,
          reason: '$texts',
        );
        expect(
          texts.where((t) => t.contains(_plain(frCa.formatMinor(123456)))),
          isEmpty,
        );
      });
    }
  }
}
