// Probe (evidence, not for master): what an invoice printed by a positioned
// layout loses against the same invoice printed by the bands, and what the
// quick view shows.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_pdf_actions.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/test_workspace_context.dart';

Workspace _business({required bool positioned}) => Workspace(
  id: 'ws-1', name: 'Demo Desks', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', environment: 'prod',
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': positioned, 'letterStandard': positioned, 'invoiceAddressWindow': true,
  },
);

Invoice _invoice({bool voided = false, bool detailed = false}) => Invoice(
  id: 'i-1', workspaceId: 'ws-1', memberId: 'm1', number: 'INV-2026-0007',
  issuedAt: DateTime.utc(2026, 9, 4), title: '2026-08', currency: 'EUR',
  memberName: 'Customer A', memberAddress: '1 Test Street\n00000 Town',
  workspaceName: 'Demo Desks', workspaceAddress: '2 Test Street\n00000 Town',
  issuerName: 'Tester', signature: 'a' * 64, totalCents: 123456,
  paper: Paper.a4.wire, documentLanguage: 'en', formatLocale: 'en_GB',
  voidedAt: voided ? DateTime.utc(2026, 9, 5) : null,
  detailed: detailed,
  attendance: detailed
      ? const [InvoiceAttendance(space: 'Attendancedesk', startsAt: '2026-08-03T09:00', endsAt: '2026-08-03T17:00', status: 'attended')]
      : const [],
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk, month', amountCents: 123456)],
);

Future<Uint8List> _print(WidgetTester tester, Invoice invoice, {
  required bool positioned, String xml = '', Uint8List? icc, InvoicePdfTemplate template = InvoicePdfTemplate.empty,
}) async {
  Uint8List? bytes;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(builder: (context) => TextButton(
      key: const ValueKey('go'),
      onPressed: () async {
        final pdf = await buildInvoicePdfFile(context, invoice, InvoicePdfFileOptions(
          reference: ActiveTaxReference.current, workspace: _business(positioned: positioned),
          facturXml: xml, colorProfile: icc, template: template,
        ));
        bytes = Uint8List.fromList(pdf.bytes);
      },
      child: const Text('go'),
    )),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('go')));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return bytes!;
}

void report(String id, String what, Object? measured) => debugPrint('PROBE $id | $what | $measured');

void main() {
  final icc = File('assets/pdf/sRGB2014.icc').readAsBytesSync();
  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets('I1 factur-x', (tester) async {
    for (final positioned in [false, true]) {
      final bytes = await _print(tester, _invoice(), positioned: positioned, xml: '<rsm:CrossIndustryInvoice/>', icc: icc);
      final raw = latin1.decode(bytes);
      report('I1', positioned ? 'letter standard' : 'bands',
          'factur-x.xml inside: ${raw.contains('factur-x.xml')}; colour profile: ${raw.contains('OutputIntent')}; '
          'author: ${raw.contains('/Author')}; producer DesKilo: ${raw.contains('DesKilo')}');
    }
    // the owner's own layout, the letter standard off
    final own = await _print(tester, _invoice(), positioned: true, xml: '<rsm:CrossIndustryInvoice/>', icc: icc,
        template: const InvoicePdfTemplate(layouts: {'invoice': '<report-layout><body><text>{{ number }}</text></body></report-layout>'}));
    report('I1', 'own layout', 'factur-x.xml inside: ${latin1.decode(own).contains('factur-x.xml')}');
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('I2 voided banner', (tester) async {
    for (final positioned in [false, true]) {
      final text = pdfPageLines(await _print(tester, _invoice(voided: true), positioned: positioned)).join(' ');
      report('I2', positioned ? 'letter standard' : 'bands',
          'the sentence "ERRONEOUS - voided on ..." is printed: ${text.contains('voided on')}; the stamp across the page: ${text.contains(en.invoiceVoidedChip.toUpperCase())}');
    }
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('I3 annex', (tester) async {
    for (final positioned in [false, true]) {
      final text = pdfPageLines(await _print(tester, _invoice(detailed: true), positioned: positioned)).join(' ');
      report('I3', positioned ? 'letter standard' : 'bands', 'attendance row printed: ${text.contains('Attendancedesk')}');
    }
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('I4 quick view against the PDF', (tester) async {
    final money = DemoMoney();
    await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: '2026-11');
    // an owner's own layout with a word that is only in it
    money.pdfTemplate = const InvoicePdfTemplate(layouts: {
      'invoice': '<report-layout><body><text>ONLYINTHELAYOUT {{ number }}</text></body></report-layout>',
    });
    final invoice = money.invoices.single.copyWith(documentLanguage: 'en', formatLocale: 'en_GB');
    await tester.pumpWidget(ProviderScope(
      overrides: [...standardTestOverrides(money: money, workspace: FakeWorkspaceRepository.withWorkspace()), testReadyWorkspaceContext()],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Consumer(builder: (context, ref, _) => TextButton(
          key: const ValueKey('go'), onPressed: () => quickViewInvoice(context, ref, invoice), child: const Text('go')))),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    report('I4', 'quick view of an invoice with an own layout',
        'preview open: ${find.byKey(const ValueKey('report-quick-preview')).evaluate().length}; '
        'says what the layout says: ${find.textContaining('ONLYINTHELAYOUT', findRichText: true).evaluate().length}; '
        'says what the default bands say ("${en.invoicePdfBilledTo}"): ${find.textContaining(en.invoicePdfBilledTo, findRichText: true).evaluate().length}');
    final pdf = await _print(tester, invoice, positioned: true, template: money.pdfTemplate);
    report('I4', 'its PDF', 'says what the layout says: ${pdfPageLines(pdf).join(' ').contains('ONLYINTHELAYOUT')}');
  }, skip: const bool.fromEnvironment('NEW'));

  testWidgets('I5 an invoice whose template has one line', (tester) async {
    final none = pdfPageLines(await _print(tester, _invoice(), positioned: true)).join(' ');
    final one = pdfPageLines(await _print(tester, _invoice(), positioned: true, template: const InvoicePdfTemplate(header: 'Thank you'))).join(' ');
    bool says(String t, String w) => t.contains(w);
    report('I5', 'nothing designed: line / amount', '${says(none, 'month')} / ${says(none, '1,234.56')}');
    report('I5', 'one line "Thank you" designed: line / amount / everything it says', '${says(one, 'month')} / ${says(one, '1,234.56')} / $one');
  });
}
