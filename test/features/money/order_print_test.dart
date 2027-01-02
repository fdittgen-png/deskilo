// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 SO5 — an order confirmation as a document. The confirmed order is
// printed through the report system as its own `order` kind: it carries the
// order's reference and the words Order confirmation, the customer, the day it
// was taken and the day it is wanted by, the lines and what the issuer froze for
// them (the net, the VAT per rate, the total) — and no invoice number: nothing
// was invoiced. A draft has no document. Quick view, save or share like every
// report.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/domain/report_order_heading.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/report_defaults_trading.dart';
import 'package:deskilo/features/money/presentation/report_layout_actions.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _aprons = StandaloneLine(
  description: 'Linen apron',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '24',
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Atelier Lumi',
    street: '3 rue des Arts',
    postalCode: '34120',
    city: 'Pezenas',
    countryCode: 'FR',
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The page of order [orderId] over a fake with a confirmed order (order-1, ORD-2026-0001: 12 aprons at 24.00 net,
/// 20 %: EUR 345.60) and a draft (order-2), with the share seam recording what it was given.
Future<List<({List<int> bytes, String name})>> _open(
  WidgetTester tester, {
  String orderId = 'order-1',
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final shared = <({List<int> bytes, String name})>[];
  var clockNow = DateTime(2026, 11, 21);
  final orders = FakeCustomerOrderRepository(clock: () => clockNow);
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => CustomerOrderScreen(orderId: orderId),
      ),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(
        fileSharer:
            ({
              required bytes,
              required fileName,
              required mimeType,
              text,
            }) async {
              shared.add((bytes: bytes, name: fileName));
              return FileShareOutcome.sent;
            },
      ),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  final read = container.read(clockProvider).now();
  final today = DateTime(read.year, read.month, read.day);
  clockNow = today;
  customers.seed(workspaceId, _lumi);
  orders
    ..seedConfirmed(
      workspaceId,
      subjectId: 'c-1',
      lines: const [_aprons],
      orderedOn: DateTime(2026, 11, 16),
      extras: (
        requestedOn: DateTime(2026, 11, 19),
        buyerReference: 'By telephone',
        notes: 'To the shop',
      ),
    )
    ..seedDraft(
      workspaceId,
      subjectId: 'c-1',
      lines: const [_aprons],
      orderedOn: addCalendarDays(today, 0),
    );
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(
      customerOrderProvider((workspaceId: workspaceId, orderId: orderId)),
    );
  await _settle(tester);
  return shared;
}

String _previewText(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('report-quick-preview')),
        matching: find.byType(Text),
      ),
    )
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .join('\n');

const _write = bool.fromEnvironment('WRITE_GOLDEN');

/// The words the bands print of an order with [data], one block per line.
String _bandWords(Map<String, Object?> data, AppLocalizations l10n) {
  final report = renderReportBands(bands: tradingDocumentBands('order', l10n), data: data)!;
  return [
    for (final b in [...report.header, ...report.body, ...report.footer])
      switch (b) {
        ReportHeading(:final text) || ReportSubheading(:final text) || ReportText(:final text) || ReportMuted(:final text) => text,
        ReportTableRow(:final cells) => cells.join(' | '),
        _ => '',
      },
  ].join('\n');
}

/// The words the letter standard's PDF prints of an order with [data], one page per line.
Future<String> _letterWords(Map<String, Object?> data, AppLocalizations l10n) async {
  final bytes = await tryLayoutPdf(
    layoutXml: resolveLayoutXmlFor(
      template: const InvoicePdfTemplate(),
      kindId: 'order',
      letterStandard: true,
      l10n: l10n,
    )!,
    data: data,
    what: 'order',
    print: LayoutPrint(documentTitle: 'order', pageLabel: l10n.invoicePdfPage),
    font: (asset) async => pw.Font.ttf(ByteData.sublistView(File(asset).readAsBytesSync())),
  );
  return pdfPageLines(bytes!).join('\n');
}

void main() {
  testWidgets(
    'a confirmed order opens as its confirmation: its reference, the customer, the days it was taken and is '
    'wanted by, the amounts it froze — and no invoice number',
    (tester) async {
      await _open(tester);
      await tester.tap(find.byKey(const ValueKey('order-print')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('order-print-quick')));
      await tester.pumpAndSettle();

      final text = _previewText(tester);
      expect(text, contains('ORD-2026-0001'));
      expect(text, contains(_en.reportDocOrder));
      expect(text, contains('Atelier Lumi'));
      expect(text, contains('Pezenas'));
      expect(text, contains('Linen apron'));
      expect(
        text,
        contains('By telephone'),
        reason: 'the customer\'s own reference',
      );
      expect(text, contains('288.00'), reason: 'the net the issuer froze');
      expect(text, contains('345.60'), reason: 'the total the issuer froze');
      expect(text, contains('To the shop'));
      expect(
        text.toLowerCase().replaceAll('after the invoice date', ''),
        isNot(contains('invoice')),
        reason: 'nothing was invoiced: no invoice word or number',
      );
    },
  );

  testWidgets('the confirmation is shared as a PDF named for the order', (
    tester,
  ) async {
    final shared = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('order-print')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('order-print-share')));
    await tester.pumpAndSettle();

    expect(shared, hasLength(1));
    expect(shared.single.name, 'order-confirmation-ord-2026-0001-atelier-lumi-2026-05-13.pdf');
    expect(String.fromCharCodes(shared.single.bytes.take(5)), '%PDF-');
  });

  testWidgets('a draft has no confirmation to share', (tester) async {
    await _open(tester, orderId: 'order-2');
    expect(find.byKey(const ValueKey('order-document')), findsNothing);
  });

  group('orderReportData', () {
    QuoteFormats formats() => (
      money: (minor) => '€${(minor / 100).toStringAsFixed(2)}',
      date: (d) => '${d.day}/${d.month}/${d.year}',
      quantity: (text) => text,
      price: (text) => text,
      percent: (p) => '${p.toStringAsFixed(0)} %',
      unitQuantity: (_, _) => null,
      minorPerMajor: 100,
    );

    CustomerOrder orderOf({String? requestedOn, String type = 'sales'}) {
      Map<String, Object?> line(
        String label,
        String net,
        String tax,
        num pct,
      ) => {
        'label': label,
        'supply': 'general',
        'vat_percent': pct,
        'commercial': {
          'version': 1,
          'line_id': 'L-$label',
          'quantity': '1',
          'unit': {'code': 'unit', 'label': 'x'},
          'unit_price': {
            'amount': net,
            'currency': 'EUR',
            'basis': 'net',
            'base_quantity': '1',
          },
          'supply': 'general',
          'tax_facts': <String, Object?>{},
          'amounts': {
            'currency': 'EUR',
            'net_minor': net,
            'tax_minor': tax,
            'gross_minor': '${int.parse(net) + int.parse(tax)}',
          },
        },
      };
      return CustomerOrder.fromJson({
        'order_id': 'o',
        'subject_id': 's',
        'reference': 'ORD-2026-0007',
        'status': 'confirmed',
        'order_type': type,
        'origin_quote_id': 'q',
        'origin_quote_reference': 'QUO-0004',
        'revisions': [
          {
            'revision': 1,
            'draft_version': 1,
            'status': 'confirmed',
            'ordered_on': '2026-11-16',
            'requested_on': requestedOn,
            'buyer_reference': 'PO-9',
            'notes': 'Thank you',
            'lines': [
              line('A', '10000', '2000', 20),
              line('B', '5000', '500', 10),
            ],
            'totals': const {'total_cents': 17500, 'currency': 'EUR'},
          },
        ],
      });
    }

    test('the reference, the days, the customer\'s reference and the quote are the order\'s; the VAT is the lines\' '
        'per rate', () {
      final order = orderOf(requestedOn: '2026-11-19');
      final data = orderReportData(
        order,
        order.current!,
        customer: (name: 'Atelier Lumi', address: '3 rue des Arts'),
        format: formats(),
        head: (kind: 'Order confirmation', issuedBy: 'Atelier du Marché'),
      );
      expect(data['number'], 'ORD-2026-0007');
      expect(data['ordered'], '16/11/2026');
      expect(data['wanted'], '19/11/2026');
      expect(data['purchase_order'], 'PO-9');
      expect(data['origin_quote'], 'QUO-0004');
      expect(data['net_total'], '€150.00');
      expect(data['total'], '€175.00');
      expect(data['vat'], hasLength(2));
      expect(data['note'], 'Thank you');
    });

    test('an order no day was asked for prints none', () {
      final order = orderOf();
      final data = orderReportData(
        order,
        order.current!,
        customer: (name: '', address: ''),
        format: formats(),
        head: (kind: '', issuedBy: ''),
      );
      expect(data['wanted'], '');
    });

    /// What an order of the kind [type] prints with, in the language of [l10n].
    Map<String, Object?> printed(AppLocalizations l10n, {String type = 'sales'}) {
      final order = orderOf(requestedOn: '2026-11-19', type: type);
      return orderReportData(
        order,
        order.current!,
        customer: (name: 'Atelier Lumi', address: '3 rue des Arts'),
        format: quoteFormatsFor(language: l10n.localeName, formatLocale: l10n.localeName, currency: 'EUR'),
        head: (kind: orderDocumentKind(l10n, order.type), issuedBy: 'Camille'),
        letterhead: const {'workspace': 'Atelier du Marché', 'workspace_address': '4 avenue de Castelnau'},
      );
    }

    test('a sales order prints as it always did, in five languages, in the bands and in the letter', () async {
      await initializeDateFormatting();
      final said = StringBuffer();
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        final data = printed(l10n);
        said
          ..writeln('== ${l10n.localeName} bands')
          ..writeln(_bandWords(data, l10n))
          ..writeln('== ${l10n.localeName} letter')
          ..writeln(await _letterWords(data, l10n));
      }
      final file = File('test/features/money/goldens/order_confirmation_printed.txt');
      if (_write) file.writeAsStringSync('$said');
      expect('$said', file.readAsStringSync(), reason: 'regenerate with --dart-define=WRITE_GOLDEN=true');
    });

    test('a return order is headed by its kind, in five languages, in the bands and in the letter', () async {
      await initializeDateFormatting();
      const kinds = {
        'en': 'Return order',
        'fr': 'Commande de retour',
        'de': 'Rücksendeauftrag',
        'es': 'Pedido de devolución',
        'it': 'Ordine di reso',
      };
      for (final MapEntry(key: language, value: kind) in kinds.entries) {
        final l10n = lookupAppLocalizations(Locale(language));
        final data = printed(l10n, type: 'return');
        final bands = _bandWords(data, l10n);
        expect(bands, contains('$kind ORD-2026-0007'), reason: '$language bands');
        expect(bands, isNot(contains(l10n.reportDocOrder)), reason: '$language bands');
        final letter = await _letterWords(data, l10n);
        expect(letter, contains('$kind ORD-2026-0007'), reason: '$language letter');
        expect(letter, isNot(contains(l10n.reportDocOrder)), reason: '$language letter');
      }
    });

    test('the default layout the command line prints is headed by the kind too; data without one keeps its title', () {
      expect(defaultLetterLayoutXml('order', const LetterStrings()), contains(orderHeading('Order confirmation')));
      expect(_bandWords({...printed(_en), 'order_kind': ''}, _en), contains('Order confirmation ORD-2026-0007'));
    });
  });
}
