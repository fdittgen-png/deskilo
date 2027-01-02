// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands around the design of an invoice is on the paper whichever design prints it: the standard letter, the
// business's own layout or the bands. The electronic invoice inside the file, the sentence on a voided invoice, the
// detail of a month and the invoices behind a regrouped one are no matter of taste, so no design can leave them out.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

/// A French business; [letter] switches the positioned layouts and the standard letter on.
Workspace _business({required bool letter}) => Workspace(
      id: 'ws-1',
      name: 'Demo Desks',
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      inviteCode: '',
      defaultLocale: 'en',
      environment: 'prod',
      featureFlags: {
        'invoicePdfTemplate': true,
        'reportDesigner': true,
        'invoicing': true,
        'reportLayouts': letter,
        'letterStandard': letter,
        'invoiceAddressWindow': true,
      },
    );

/// An issued invoice of one line, [voided] or [detailed] as the test asks.
Invoice _invoice({String number = 'INV-2026-0007', bool voided = false, bool detailed = false}) => Invoice(
      id: 'i-$number',
      workspaceId: 'ws-1',
      memberId: 'm1',
      number: number,
      issuedAt: DateTime.utc(2026, 9, 4),
      title: '2026-08',
      currency: 'EUR',
      memberName: 'Customer A',
      memberAddress: '1 Test Street\n00000 Town',
      workspaceName: 'Demo Desks',
      workspaceAddress: '2 Test Street\n00000 Town',
      issuerName: 'Tester',
      signature: 'a' * 64,
      totalCents: 123456,
      paper: Paper.a4.wire,
      documentLanguage: 'en',
      formatLocale: 'en_GB',
      voidedAt: voided ? DateTime.utc(2026, 9, 5) : null,
      detailed: detailed,
      attendance: detailed
          ? const [
              InvoiceAttendance(
                space: 'Attendancedesk',
                startsAt: '2026-08-03T09:00',
                endsAt: '2026-08-03T17:00',
                status: 'attended',
              ),
            ]
          : const [],
      lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk, month', amountCents: 123456)],
    );

/// The ways an invoice is printed: by the bands, by the standard letter, by a layout the business made itself.
const _ownLayout = InvoicePdfTemplate(layouts: {
  'invoice': '<report-layout><body><text>MYDESIGN {{ number }}</text></body></report-layout>',
});
final Map<String, ({Workspace workspace, InvoicePdfTemplate template})> _designs = {
  'the bands': (workspace: _business(letter: false), template: InvoicePdfTemplate.empty),
  'the standard letter': (workspace: _business(letter: true), template: InvoicePdfTemplate.empty),
  'an own layout': (workspace: _business(letter: true), template: _ownLayout),
};

/// The file the app makes of [invoice] with the design called [design].
Future<Uint8List> _print(
  WidgetTester tester,
  Invoice invoice,
  String design, {
  String facturXml = '',
  Uint8List? colorProfile,
  List<Invoice> annexInvoices = const [],
  bool proforma = false,
}) async {
  final (:workspace, :template) = _designs[design]!;
  Uint8List? bytes;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final pdf = await buildInvoicePdfFile(
            context,
            invoice,
            InvoicePdfFileOptions(
              reference: ActiveTaxReference.current,
              workspace: workspace,
              template: template,
              facturXml: facturXml,
              colorProfile: colorProfile,
              annexInvoices: [
                for (final source in annexInvoices)
                  (
                    invoice: source,
                    options: InvoicePdfFileOptions(
                        reference: ActiveTaxReference.current, workspace: workspace, template: template),
                  ),
              ],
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
    await tester.tap(find.text('go'));
    await untilReal(() => bytes != null, what: 'the invoice PDF');
  });
  return bytes!;
}

/// The words of [pdf], page after page.
String _wordsOf(Uint8List pdf) => pdfPageLines(pdf).join(' ');

void main() {
  for (final design in _designs.keys) {
    testWidgets('an electronic invoice printed by $design carries its data', (tester) async {
      final pdf = latin1.decode(await _print(
        tester,
        _invoice(),
        design,
        facturXml: '<rsm:CrossIndustryInvoice/>',
        colorProfile: File('assets/pdf/sRGB2014.icc').readAsBytesSync(),
      ));
      expect(pdf, contains('factur-x.xml'));
      expect(pdf, contains('OutputIntent'), reason: 'the colour profile PDF/A asks for');
      expect(pdf, contains('/Author'));
      expect(pdf, contains('/Producer'));
    });

    testWidgets('a plain invoice printed by $design names its author and carries no data', (tester) async {
      final pdf = latin1.decode(await _print(tester, _invoice(), design));
      expect(pdf, contains('/Author'));
      expect(pdf, isNot(contains('factur-x.xml')));
    });

    testWidgets('a voided invoice printed by $design says so in a sentence before its lines', (tester) async {
      final words = _wordsOf(await _print(tester, _invoice(voided: true), design));
      expect(words, contains('voided on'));
      expect(words.indexOf('voided on'), lessThan(words.indexOf(design == 'an own layout' ? 'MYDESIGN' : 'month')));
      expect(_wordsOf(await _print(tester, _invoice(), design)), isNot(contains('voided on')));
    });

    testWidgets('a detailed invoice printed by $design ends on its attendance, then its signature', (tester) async {
      final words = _wordsOf(await _print(tester, _invoice(detailed: true), design));
      expect(words, contains('Attendancedesk'));
      expect(words.indexOf('Attendancedesk'), lessThan(words.indexOf('aaaaaaaa')));
      expect(_wordsOf(await _print(tester, _invoice(), design)), isNot(contains('Attendancedesk')));
    });

    testWidgets('a regrouped invoice printed by $design is followed by the invoices behind it', (tester) async {
      final words = _wordsOf(await _print(tester, _invoice(), design, annexInvoices: [_invoice(number: 'INV-2026-0003')]));
      expect(words, contains('INV-2026-0003'));
    });
  }
}
