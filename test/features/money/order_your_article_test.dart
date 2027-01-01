// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer calls the article of an order's line: on the order's page, on the printed confirmation and on the note
// that goes with the goods, on paper in the language the business writes to its customers. A line without a code says
// nothing, and a code that a confirmation froze stays whatever the customer's codes say later.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/delivery_note_report.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/presentation/report_defaults_trading.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _fr = lookupAppLocalizations(const Locale('fr'));
final _now = DateTime(2026, 12, 20);

/// What [kind] prints of [data] when the business designed nothing: the bands, then the letter standard's PDF.
Future<List<String>> _papers(String kind, Map<String, Object?> data, AppLocalizations l10n) async {
  final report = renderReportBands(bands: tradingDocumentBands(kind, l10n), data: data)!;
  final bands = [
    for (final b in report.body)
      switch (b) {
        ReportText(:final text) || ReportMuted(:final text) => text,
        ReportTableRow(:final cells) => cells.join(' | '),
        _ => '',
      },
  ].join('\n');
  final letter = await tryLayoutPdf(
    layoutXml: resolveLayoutXmlFor(template: const InvoicePdfTemplate(), kindId: kind, letterStandard: true, l10n: l10n)!,
    data: data,
    what: kind,
    print: LayoutPrint(documentTitle: kind, pageLabel: l10n.invoicePdfPage),
    font: (asset) async => pw.Font.ttf(ByteData.sublistView(File(asset).readAsBytesSync())),
  );
  return [bands, pdfPageLines(letter!).join('\n')];
}

/// A line of a confirmed order as the server froze it.
Map<String, Object?> _frozenLine(String label) => {
  'label': label,
  'supply': 'goods',
  'vat_percent': 20,
  'commercial': {
    'version': 1,
    'line_id': 'L-$label',
    'quantity': '1',
    'unit': {'code': 'unit', 'label': 'x'},
    'unit_price': {'amount': '100', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {'currency': 'EUR', 'net_minor': '10000', 'tax_minor': '2000', 'gross_minor': '12000'},
  },
};

/// The confirmation of mugs and bowls, whose mugs the customer calls [code], in the language of [l10n]; null: the server
/// names no code, as with the function off.
Map<String, Object?> _confirmation(AppLocalizations l10n, String? code) {
  final order = CustomerOrder.fromJson({
    'order_id': 'o',
    'subject_id': 's',
    'reference': 'ORD-1',
    'status': 'confirmed',
    'revisions': [
      {
        'revision': 1,
        'draft_version': 1,
        'status': 'confirmed',
        'ordered_on': '2026-12-16',
        'lines': [_frozenLine('Mugs'), _frozenLine('Bowls')],
        'totals': const {'total_cents': 24000, 'currency': 'EUR'},
        if (code != null) ...{
          'line_customer_code': {
            'L-Mugs': {'code': code, 'kind': 'reference'},
          },
          'line_customer_code_frozen': true,
        },
      },
    ],
  });
  return orderReportData(
    order,
    order.current!,
    customer: (name: 'Atelier Lumi', address: '3 rue des Arts'),
    format: quoteFormatsFor(language: l10n.localeName, formatLocale: l10n.localeName, currency: 'EUR'),
    head: (kind: l10n.reportDocOrder, issuedBy: 'Camille'),
  );
}

/// The note of mugs and bowls; [codes] are what the customer calls them, by line.
Map<String, Object?> _note(Map<String, String> codes) {
  final delivery = GoodsDelivery(
    id: 'd1',
    deliveredAt: _now,
    lines: {'mugs': ExactQuantity.parse('2'), 'bowls': ExactQuantity.parse('1')},
  );
  return deliveryNoteReportData(
    delivery,
    goods: (
      document: (
        lines: [
          (lineId: 'mugs', label: 'Mugs', quantity: ExactQuantity.parse('2')),
          (lineId: 'bowls', label: 'Bowls', quantity: ExactQuantity.parse('1')),
        ],
        customerCodes: codes,
      ),
      tracked: const {'mugs': 'Lot L7'},
      credited: const {},
    ),
    deliveries: [delivery],
    heading: (
      source: 'ORD-1',
      customer: (name: 'Atelier Lumi', address: '3 rue des Arts'),
      issuedBy: 'Camille',
      purchaseOrder: '',
      letterhead: const {'workspace': 'Atelier du Port', 'workspace_address': '1 quai Sud'},
    ),
    format: (date: (day) => '${day.day}/${day.month}/${day.year}', quantity: (text) => text),
  );
}

/// Answers one delivery of the order's mugs, of which nothing is tracked.
class _Port implements GoodsDeliveryPort {
  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => const DeliveryFacts();

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => [
    GoodsDelivery(id: 'd1', deliveredAt: _now, lines: {'mugs': ExactQuantity.parse('5')}),
  ];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the customer calls the lines of an order today; null while the function is off.
class _Codes {
  Map<String, Object?>? today = {
    'mugs': {'code': 'LUMI-MUG', 'kind': 'reference'},
  };
}

/// Lets the futures and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the page of a confirmed order of mugs and bowls with one delivery, for a person who reads English in a business
/// that writes in French. [before] changes the codes once the order was confirmed.
Future<void> _open(WidgetTester tester, _Codes codes, {
  VoidCallback? before,
  Size size = const Size(900, 2400),
  double? textScale,
}) async {
  final business = FakeWorkspaceRepository.withWorkspace();
  business.workspaces[0] = business.workspaces[0].copyWith(countryCode: 'FR', defaultLocale: 'fr');
  final orders = FakeCustomerOrderRepository(clock: () => _now)
    ..customerCodes = ((_, _) => codes.today)
    ..seedConfirmed(
      business.workspaces[0].id,
      subjectId: 'c-1',
      lines: const [
        StandaloneLine(
          lineId: 'mugs', description: 'Mugs', quantity: '20', unitCode: 'C62', unitLabel: 'piece', unitPrice: '10', supply: 'goods',
        ),
        StandaloneLine(
          lineId: 'bowls', description: 'Bowls', quantity: '2', unitCode: 'C62', unitLabel: 'piece', unitPrice: '12', supply: 'goods',
        ),
      ],
      orderedOn: _now,
    );
  before?.call();
  await pumpApp(
    tester,
    const CustomerOrderScreen(orderId: 'order-1'),
    size: size,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(workspace: business),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      goodsDeliveryPortProvider.overrideWithValue(_Port()),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.salesOrders, WorkspaceFeature.goodsDelivery}),
    ],
  );
  await _settle(tester);
}

/// Presses the control [open] and then the quick view of [print], and gives the words of the paper shown.
Future<String> _paper(WidgetTester tester, String open, String print) async {
  await tester.ensureVisible(_key(open));
  await tester.pump();
  await tester.tap(_key(open));
  await tester.pumpAndSettle();
  await tester.tap(_key('$print-quick'));
  await tester.pumpAndSettle();
  final words = [
    for (final t in tester.widgetList<Text>(find.descendant(of: _key('report-quick-preview'), matching: find.byType(Text))))
      t.data ?? t.textSpan?.toPlainText() ?? '',
  ].join('\n');
  Navigator.of(tester.element(_key('report-quick-preview'))).pop();
  await tester.pumpAndSettle();
  return words;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the confirmation says it under its line in the language of the paper, and nothing without a code', () async {
    await initializeDateFormatting();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final said = l10n.orderLineYourArticle('LUMI-MUG');
      for (final paper in await _papers('order', _confirmation(l10n, 'LUMI-MUG'), l10n)) {
        final (mugs, code, bowls) = (paper.indexOf('Mugs'), paper.indexOf(said), paper.indexOf('Bowls'));
        expect(mugs >= 0 && mugs < code && code < bowls, isTrue, reason: '${l10n.localeName}: $paper');
        expect(said.allMatches(paper), hasLength(1));
      }
      final word = said.split('LUMI-MUG').first.trim();
      for (final paper in await _papers('order', _confirmation(l10n, null), l10n)) {
        expect(paper, allOf(contains('Mugs'), isNot(contains(word))), reason: l10n.localeName);
      }
    }
  });

  test('the note says it under its line, before the lot that left, and nothing without a code', () async {
    await initializeDateFormatting();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final said = l10n.orderLineYourArticle('LUMI-MUG');
      for (final paper in await _papers('delivery_note', _note(const {'mugs': 'LUMI-MUG'}), l10n)) {
        final at = [for (final word in ['Mugs', said, 'Lot L7', 'Bowls']) paper.indexOf(word)];
        expect(at, isNot(contains(-1)), reason: '${l10n.localeName}: $paper');
        expect(at, [...at]..sort(), reason: '${l10n.localeName}: $paper');
      }
      for (final paper in await _papers('delivery_note', _note(const {}), l10n)) {
        expect(paper, isNot(contains(said.split('LUMI-MUG').first.trim())), reason: l10n.localeName);
      }
    }
  });

  testWidgets('page, confirmation and note keep the code the confirmation froze, each in its language', (tester) async {
    final codes = _Codes();
    await _open(
      tester,
      codes,
      before: () => codes.today = {
        'mugs': {'code': 'LUMI-NEW', 'kind': 'reference'},
      },
    );
    expect(find.descendant(of: _key('order-line-0'), matching: find.text(_en.orderLineYourArticle('LUMI-MUG'))), findsOneWidget);
    expect(_key('order-line-1-your-article'), findsNothing);
    for (final (open, print) in [('order-print', 'order-print'), ('goods-delivery-note-d1', 'delivery-note-print')]) {
      final paper = await _paper(tester, open, print);
      expect(paper, contains(_fr.orderLineYourArticle('LUMI-MUG')), reason: print);
      expect(paper, isNot(contains('LUMI-NEW')), reason: print);
    }
  });

  testWidgets('switched off since, the server names no code: the page and the papers say nothing of it', (tester) async {
    final codes = _Codes();
    await _open(tester, codes, before: () => codes.today = null);
    expect(find.textContaining('LUMI-MUG'), findsNothing);
    for (final (open, print) in [('order-print', 'order-print'), ('goods-delivery-note-d1', 'delivery-note-print')]) {
      final paper = await _paper(tester, open, print);
      expect(paper, contains('Mugs'), reason: print);
      expect(paper, isNot(contains('LUMI-MUG')), reason: print);
    }
  });

  testWidgets('switched on after the confirmation, the order gets no code: its customer was told none', (tester) async {
    final codes = _Codes()..today = null;
    await _open(tester, codes, before: () => codes.today = _Codes().today);
    expect(_key('order-line-0'), findsOneWidget);
    expect(find.textContaining('LUMI-MUG'), findsNothing);
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('the line holds a long code at $width px, in large type too', (tester) async {
      final long = 'LUMI-${'X' * 91}';
      final codes = _Codes()
        ..today = {
          'mugs': {'code': long, 'kind': 'reference'},
        };
      for (final scale in [1.0, 1.3]) {
        await _open(tester, codes, size: Size(width, 2400), textScale: scale);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.text(_en.orderLineYourArticle(long))).right, lessThanOrEqualTo(width));
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
