// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4859 -- a credit note's sheet states the tax inside it as its invoice's does (a negative VAT row), and offers no
// goods to deliver: it takes goods back, it sends none. Its invoice, with goods deliveries on, keeps both.
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Map<String, Object?> _cable(int sign) => {
  'kind': 'goods',
  'label': 'Installation cable',
  'quantity': 4,
  'amount_cents': sign * 648,
  'vat_percent': 20,
  'commercial': {
    'version': 1,
    'line_id': 'L-1',
    'quantity': '4',
    'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
    'unit_price': {'amount': '1.35', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '${sign * 540}',
      'tax_minor': '${sign * 108}',
      'gross_minor': '${sign * 648}',
    },
  },
};

Invoice _document({required bool credit}) {
  final sign = credit ? -1 : 1;
  return Invoice(
    id: credit ? 'cn-1' : 'inv-1',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: credit ? 'CN-2026-0001' : 'INV-2026-0002',
    issuedAt: DateTime(2026, 5, 13),
    title: 'Goods',
    lines: [invoiceLineFromSnapshot(_cable(sign))],
    totalCents: sign * 648,
    currency: 'EUR',
    memberName: 'Domaine des Aires',
    memberAddress: '',
    workspaceName: 'Atelier',
    workspaceAddress: '',
    issuerName: 'Ada',
    signature: 'f' * 64,
    creditOfInvoiceId: credit ? 'inv-1' : null,
    vatTotals: [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: sign * 648,
        netCents: sign * 540,
        vatCents: sign * 108,
      ),
    ],
  );
}

Future<void> _openSheet(WidgetTester tester, Invoice invoice) async {
  tester.view.physicalSize = const Size(1440, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: {'invoicing': true, 'services': true, 'stockManagement': true, 'goodsDelivery': true},
        ),
        money: DemoMoney(),
      ),
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(invoice: invoice, match: null, canIssue: true, isEu: true),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the invoice states its VAT and offers its goods to deliver', (tester) async {
    await _openSheet(tester, _document(credit: false));
    expect(find.byKey(const ValueKey('invoice-detail-vat-20.0')), findsOneWidget);
    expect(find.byKey(const ValueKey('goods-delivery')), findsOneWidget);
  });

  testWidgets('#4859 the credit note states its VAT and offers nothing to deliver', (tester) async {
    await _openSheet(tester, _document(credit: true));
    expect(find.byKey(const ValueKey('invoice-detail-vat-20.0')), findsOneWidget,
        reason: 'the tax inside a credit note is stated as its invoice states it');
    expect(find.byKey(const ValueKey('goods-delivery')), findsNothing,
        reason: 'a credit note takes goods back, it sends none');
    expect(tester.takeException(), isNull);
  });
}
