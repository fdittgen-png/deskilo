// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill compared with its order once a credit note took something off its price: the books charged stay as many as they
// were, and their price is the one after the note.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/application/purchase_bill_match.dart';
import 'package:deskilo/features/money/data/supabase_purchase_order_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// [quantity] books that come to [net] before VAT and [gross] with it.
MatchBillLine _books(String quantity, int net, int gross) =>
    MatchBillLine(serviceId: 'book', description: 'Book', quantity: _q(quantity), unit: 'piece', netCents: net, grossCents: gross);

/// Ten books ordered at 12.00 plus 5.5 %, of which [accepted] came, with [bills].
OrderBills _order(List<MatchBill> bills, {String accepted = '5'}) => OrderBills(
  order: PurchaseOrder(
    id: 'o-1', reference: 'PO-1', supplierId: 's-1', supplierName: 'Livrio', state: PurchaseOrderState.received, currency: 'EUR', revision: 1,
    lines: [
      PurchaseOrderLine(
        lineNo: 1, serviceId: 'book', description: 'Book', quantity: 10, unit: 'piece', unitPriceCents: 1200, vatRatePercent: 5.5,
        receivedQuantity: _q(accepted)),
    ],
  ),
  receipts: const [],
  bills: bills,
);

/// Five books billed at 13.00, less [credits] of their price.
MatchBill _bill({List<MatchBillLine> credits = const []}) =>
    MatchBill(id: 'b-1', approved: true, lines: [_books('5', 6500, 6858)], priceCredits: credits);

LineComparison _compared(OrderBills of, {String id = 'b-1', List<MatchBillLine>? proposed}) => compareBill(
  of: of, billCurrency: 'EUR', proposed: proposed ?? of.bills.first.lines, billId: id).lines.single;

/// A server with one order, its bill and an applied note of its price; one [withoutPriceCredits] has no such column yet.
SupabaseClient _server(List<Uri> asked, {bool withoutPriceCredits = false}) {
  return SupabaseClient(
    'http://localhost:54321',
    'anon',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      asked.add(request.url);
      final notes = request.url.queryParameters.containsKey('original_document_id');
      if (notes && withoutPriceCredits) {
        return http.Response(
          jsonEncode({'code': PgCode.undefinedColumn, 'message': 'column purchase_lines_1.price_only does not exist'}),
          400,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }
      final Object body = switch (request.url.pathSegments.last) {
        'purchase_orders' => {
          'id': 'o-1', 'reference': 'PO-1', 'supplier_id': 's-1', 'state': 'received', 'currency': 'EUR', 'revision': 1,
          'purchase_order_lines': [
            {'line_no': 1, 'service_id': 'book', 'description': 'Book', 'quantity': 5, 'unit': 'piece', 'unit_price_cents': 1200,
              'vat_rate_percent': 5.5, 'received_quantity': 5},
          ],
        },
        'purchase_documents' when notes => [
          {
            'id': 'n-1', 'original_document_id': 'b-1',
            'purchase_lines': [
              {'line_no': 1, 'description': 'Book', 'service_id': 'book', 'quantity': 0, 'unit': 'piece', 'gross_cents': 528, 'net_cents': 500, 'tax_cents': 28},
            ],
          },
        ],
        'purchase_documents' when request.url.queryParameters.containsKey('purchase_order_id') => [
          {
            'id': 'b-1', 'kind': 'bill', 'state': 'approved', 'original_reference': 'F-1', 'currency': 'EUR',
            'purchase_lines': [
              {'line_no': 1, 'description': 'Book', 'service_id': 'book', 'quantity': 5, 'unit': 'piece', 'gross_cents': 6858, 'net_cents': 6500, 'tax_cents': 358},
            ],
          },
        ],
        'purchase_documents' => {'purchase_order_id': 'o-1'},
        _ => const <Object?>[],
      };
      return http.Response(jsonEncode(body), 200, request: request, headers: {'content-type': 'application/json', 'content-range': '0-0/1'});
    }),
  );
}

void main() {
  test('five books billed at 13.00 and credited 5.00: five books charged, at the price of the order', () {
    final before = _compared(_order([_bill()]));
    expect((before.proposed, before.priceDifferenceCents, before.exposureCents), (_q('5'), 500, 500));
    final after = _compared(_order([_bill(credits: [_books('0', 500, 528)])]));
    expect((after.proposed, after.unmatched, after.priceDifferenceCents, after.exposureCents), (_q('5'), ExactQuantity.zero, 0, 0));
    expect(after.matches, isTrue);
  });

  test('a second credit of the same line counts beside the first', () {
    final l = _compared(_order([_bill(credits: [_books('0', 200, 211), _books('0', 300, 317)])]));
    expect((l.proposed, l.priceDifferenceCents), (_q('5'), 0));
    final less = _compared(_order([_bill(credits: [_books('0', 200, 211)])]));
    expect((less.proposed, less.priceDifferenceCents), (_q('5'), 300));
  });

  test('the next bill of the order still has five books to charge, at the price the first one has after its credit', () {
    BillLineUse use(PurchaseOrderLine _) => (purpose: PurchasePurpose.stock, isService: false, deductiblePct: 100);
    final of = _order([_bill(credits: [_books('0', 500, 528)])], accepted: '10');
    final l = _compared(of, id: 'b-2', proposed: [_books('5', 6000, 6330)]);
    expect((l.billedBefore, l.available, l.matches), (_q('5'), _q('5'), true));
    final next = billLinesOf(of, useOf: use).single;
    expect((next.item!.quantity, next.grossCents), (5, 6330));
  });

  test('the bills of an order are read with what applied notes took off their prices', () async {
    final asked = <Uri>[];
    final view = await readBillMatch(SupabasePurchaseOrderRepository(_server(asked)), workspaceId: 'ws-1', billId: 'b-1', currency: 'EUR');
    final l = view.comparison.lines.single;
    expect((l.proposed, l.priceDifferenceCents), (_q('5'), 0));
    final notes = asked.singleWhere((u) => u.queryParameters.containsKey('original_document_id')).queryParameters;
    expect(
      (notes['kind'], notes['state'], notes['purchase_lines.price_only'], notes['original_document_id']),
      ('eq.credit_note', 'eq.approved', 'eq.true', 'in.("b-1")'),
      reason: 'only a note that is applied changes the price',
    );
  });

  test('a server from before the credit of a price still shows the order and its bills', () async {
    final repository = SupabasePurchaseOrderRepository(_server([], withoutPriceCredits: true));
    final view = await readBillMatch(repository, workspaceId: 'ws-1', billId: 'b-1', currency: 'EUR');
    expect(view.comparison.lines.single.priceDifferenceCents, 500);
  });
}
