// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice is never held back by the design the business made for it: own
// bands that are taller than a page give way to the built-in sheet, which is
// said and traced with the place in the design. A proforma keeps the bands
// that were designed for it, whatever layout the invoice has.
import 'dart:typed_data';

import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';

/// A layout the engine prints, telling that it was the one used.
const _invoiceLayout = '<report-layout><body><text>Layout of the invoice</text></body></report-layout>';

/// One row that no page is tall enough for.
final _tallBand = 'Label | ${List.filled(6000, 'word').join(' ')}';

/// The business, with layouts and the letter standard switched on.
const _workspace = Workspace(
  id: 'ws-1', name: 'Test Space', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', environment: 'prod',
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': true, 'letterStandard': true,
  },
);

/// One invoice of one line; without a [number] it is one that was not issued.
Invoice _invoiceOf({String number = 'INV-2026-0042'}) => Invoice(
  id: 'i1', workspaceId: 'ws-1', memberId: 'member-1', number: number,
  issuedAt: DateTime(2026, 7, 31), title: '2026-07', period: '2026-07',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: 1000)],
  totalCents: 1000, currency: 'EUR', memberName: 'Ana Martin', memberAddress: '1 Rue Test, 34120 Pezenas',
  workspaceName: 'Test Space', workspaceAddress: '2 Place du Marche, 34120 Pezenas', issuerName: 'Flo',
  signature: 'f' * 64, documentLanguage: 'en', formatLocale: 'en',
);

/// The [invoice] (or its proforma) printed the way the app prints it, as the
/// text of its pages.
Future<String> _print(WidgetTester tester, InvoicePdfTemplate template, {bool proforma = false, Invoice? invoice}) async {
  late BuildContext page;
  await pumpApp(tester, Builder(builder: (context) {
    page = context;
    return const SizedBox();
  }));
  final made = await tester.runAsync(() => buildInvoicePdfFile(page, invoice ?? _invoiceOf(), InvoicePdfFileOptions(
    reference: ActiveTaxReference.current, workspace: _workspace, template: template, proforma: proforma)));
  return pdfPageLines(Uint8List.fromList(made!.bytes)).join('\n');
}

void main() {
  setUp(designFallbacks.take);

  testWidgets('own bands taller than a page give way to the built-in sheet, said and traced with their place',
      (tester) async {
    final text = await _print(tester, InvoicePdfTemplate(body: _tallBand));
    expect(text, allOf(contains('INV-2026-0042'), contains('Desk')));
    expect(designFallbacks.take(), isTrue);
    final traced = TraceLogger.instance.entries.map((entry) => entry.message);
    expect(traced, contains(allOf(contains('INV-2026-0042'), contains('is taller than a page'), contains('tooTall'))));
  });

  testWidgets('a proforma that has no number yet is traced by its month, without the customer\'s name', (tester) async {
    const refused = InvoicePdfTemplate(layouts: {'invoice': '<report-layout><body><no-such-element/></body></report-layout>'});
    final text = await _print(tester, refused, proforma: true, invoice: _invoiceOf(number: ''));
    expect(text, contains('Ana Martin'));
    final traced = TraceLogger.instance.entries.map((entry) => entry.message);
    expect(traced, contains(contains('a proforma of')));
    expect(traced, everyElement(isNot(anyOf(contains('Ana'), contains('Martin')))));
  });

  testWidgets('own bands that fit are printed and nothing is said', (tester) async {
    expect(await _print(tester, const InvoicePdfTemplate(body: 'Bands of the invoice')), contains('Bands of the invoice'));
    expect(designFallbacks.take(), isFalse);
  });

  testWidgets('a proforma keeps the bands designed for it, also where the invoice has a layout', (tester) async {
    const bands = ReportBands(body: 'Bands of the proforma');
    const both = InvoicePdfTemplate(layouts: {'invoice': _invoiceLayout}, proforma: bands);
    expect(await _print(tester, both, proforma: true),
        allOf(contains('Bands of the proforma'), isNot(contains('Layout of the invoice'))));
    expect(await _print(tester, both), contains('Layout of the invoice'));
  });

  testWidgets('a proforma without a design of its own borrows the invoice\'s; its own layout wins over its bands',
      (tester) async {
    const borrowed = InvoicePdfTemplate(layouts: {'invoice': _invoiceLayout});
    expect(await _print(tester, borrowed, proforma: true), contains('Layout of the invoice'));
    const own = InvoicePdfTemplate(
      layouts: {
        'invoice': _invoiceLayout,
        'proforma': '<report-layout><body><text>Layout of the proforma</text></body></report-layout>',
      },
      proforma: ReportBands(body: 'Bands of the proforma'),
    );
    expect(await _print(tester, own, proforma: true), contains('Layout of the proforma'));
  });
}
