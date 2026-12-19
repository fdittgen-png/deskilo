// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 SO5 — an order confirmation as a document. The confirmed order is
// printed through the report system as its own `order` kind: it carries the
// order's reference and the words Order confirmation, the customer, the day it
// was taken and the day it is wanted by, the lines and what the issuer froze for
// them (the net, the VAT per rate, the total) — and no invoice number: nothing
// was invoiced. A draft has no document. Quick view, save or share like every
// report.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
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
    expect(shared.single.name, 'order-ORD-2026-0001.pdf');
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
    );

    CustomerOrder orderOf({String? requestedOn}) {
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
        issuedBy: 'Atelier du Marché',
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
        issuedBy: '',
      );
      expect(data['wanted'], '');
    });
  });
}
