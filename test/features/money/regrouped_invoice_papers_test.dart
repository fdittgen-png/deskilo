// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices printed behind a collective invoice: each on the paper of an invoice of its own, in the file as in the
// preview, with the stamp that says which invoice took it over.
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/widgets/report_preview.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/screens/invoices.dart' show invoicePageMore, openInvoice, pumpInvoices;
import 'goods_due_fixture.dart';

/// A text on one line, as a page of a PDF is read.
String _flat(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Two invoices of one customer, and the paid invoice that regrouped them.
Future<({DemoMoney money, Invoice front, List<Invoice> behind})> _regrouped() async {
  final money = DemoMoney();
  final sources = [
    for (final period in ['2026-01', '2026-02'])
      await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: period),
  ];
  final id = await money.invoiceCommands
      .settleInvoices(workspaceId: 'ws-1', memberId: 'member-1', invoiceIds: sources);
  Invoice byId(String id) => money.invoices.firstWhere((i) => i.id == id);
  await money.invoiceCommands.matchInvoice(
    invoiceId: id,
    paymentLedgerId: money.seedPayment('member-1', byId(id).totalCents, period: '2026-01'),
    resolution: MatchResolution.exact,
  );
  return (money: money, front: byId(id), behind: [for (final source in sources) byId(source)]);
}

/// The pages of the file of [front] with the invoices [behind] it, each on one line, printed by the designs of [template].
Future<List<String>> _pages(
  WidgetTester tester,
  Invoice front,
  List<Invoice> behind, {
  InvoicePdfTemplate template = InvoicePdfTemplate.empty,
}) async {
  const business = Workspace(
    id: 'ws', name: 'Atelier du Marché', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris',
    inviteCode: '', defaultLocale: 'fr', environment: 'prod', vatRegime: 'vat_registered', vatId: 'FR32732829320',
    featureFlags: {'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true, 'letterStandard': false},
  );
  InvoicePdfFileOptions options([List<RegroupedInvoice> further = const []]) => InvoicePdfFileOptions(
      reference: ActiveTaxReference.current, workspace: business, template: template, annexInvoices: further);
  Uint8List? bytes;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final pdf = await buildInvoicePdfFile(
              context, front, options([for (final source in behind) (invoice: source, options: options())]));
          bytes = Uint8List.fromList(pdf.bytes);
        },
        child: const Text('go'),
      ),
    ),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.text('go'));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return [for (final page in pdfPageLines(bytes!)) _flat(page)];
}

/// The invoice [number] of [customer] over [gross] cents with 20 % of tax in them.
Invoice _sold(String number, String customer, int gross, {String reference = ''}) => dueInvoice(
      number, DateTime(2026, 12, 27), [dueLine('general', gross, 20, '2026-12-27')],
    ).copyWith(buyerParty: InvoiceParty(name: customer, city: 'Lyon', country: 'FR', reference: reference));

void main() {
  setUpAll(initializeDateFormatting);

  testWidgets('each further page has its own number, customer, line before tax, totals and the stamp', (tester) async {
    final pages = await _pages(tester, _sold('F-9', 'Client Martin', 36000),
        [_sold('F-1', 'Client Martin', 12000), _sold('F-2', 'Atelier Durand', 24000)]);
    expect(pages, hasLength(3));
    for (final (page, number, customer, net, tax, gross) in [
      (pages[1], 'F-1', 'Client Martin', '100,00', '20,00', '120,00'),
      (pages[2], 'F-2', 'Atelier Durand', '200,00', '40,00', '240,00'),
    ]) {
      for (final said in [number, customer, net, tax, gross, 'REGROUPÉE DANS F-9']) {
        expect(page, contains(said), reason: '$said in $page');
      }
      // the line says its amount before tax, and the totals say it once more
      expect(net.allMatches(page).length, greaterThanOrEqualTo(2), reason: page);
    }
    expect(pages.first, isNot(contains('REGROUPÉE')));
  });

  testWidgets('a further page that an own design has no room for gives way alone', (tester) async {
    // the foot of a page holds no ninety lines, and only the invoice with a reference has them
    final terms = [for (var i = 1; i <= 90; i++) 'clause $i'].join('\n\n');
    final own = InvoicePdfTemplate(
        header: 'MYDESIGN {{ number }}', body: '{{ total }}',
        footer: '{% if buyer_reference != "" %}$terms{% endif %}');
    designFallbacks.take();
    final pages = await _pages(tester, _sold('F-9', 'Client Martin', 36000),
        [_sold('F-1', 'Client Martin', 12000), _sold('F-2', 'Atelier Durand', 24000, reference: 'BC-77')], template: own);
    expect(pages[0], contains('MYDESIGN F-9'));
    expect(pages[1], contains('MYDESIGN F-1'));
    final shipped = pages.skip(2).join(' ');
    expect(shipped, isNot(contains('MYDESIGN')));
    expect(shipped, allOf(contains('F-2'), contains('Atelier Durand'), contains('200,00'), contains('240,00')));
    expect(designFallbacks.take(), isTrue);
  });

  testWidgets('the file and the preview say the same of each regrouped invoice', (tester) async {
    final r = await _regrouped();
    Uint8List? file;
    await pumpInvoices(tester, money: r.money, saver: ({required bytes, required fileName}) async {
      file = Uint8List.fromList(bytes);
      return 'Download/$fileName';
    });
    await openInvoice(tester, r.front.id);
    await invoicePageMore(tester, 'invoice-more-download');
    await tester.tap(find.byKey(const ValueKey('invoice-annex-with')));
    await tester.pumpAndSettle();
    final pages = [for (final page in pdfPageLines(file!)) _flat(page)];

    await openInvoice(tester, r.front.id);
    await invoicePageMore(tester, 'invoice-more-view');
    await tester.tap(find.byKey(const ValueKey('invoice-annex-with')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final source in r.behind) {
      final page = pages.singleWhere((page) =>
          page.contains(source.number) && page.contains('ZUSAMMENGEFASST IN ${r.front.number}'));
      final sheet = find.byKey(ValueKey('preview-annex-${source.number}'));
      expect(sheet, findsOneWidget, reason: source.number);
      final shown = [
        for (final text in tester.widgetList<Text>(find.descendant(of: sheet, matching: find.byType(Text))))
          _flat(text.data ?? text.textSpan?.toPlainText() ?? ''),
      ].where((text) => text.isNotEmpty);
      expect(shown, isNotEmpty);
      for (final text in shown) {
        expect(page, contains(text), reason: '${source.number} on the screen');
      }
    }
    expect(find.byType(ReportBlocksView), findsNWidgets(3));
  });
}
