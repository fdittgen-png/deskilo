// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the seller of a shared order says it ships, without a page: what the server's row says, what a receipt proposes,
// and the day an order is expected on.
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/providers/recorded_purchases.dart';
import 'package:flutter_test/flutter_test.dart';

/// A row of `counterparts_v1` the buyer reads, with [more] of what the server says.
Counterpart _row(Map<String, Object?> more) => Counterpart.fromJson({
  'id': 'c1', 'side': 'buyer', 'partner_name': 'Boismont', 'origin': 'purchase_order', 'received': false,
  'state': 'linked', 'version': 1, 'revision': 1, 'proposed_at': '2026-12-22T09:00:00Z',
  'payload': const {'reference': 'PO-4', 'currency': 'EUR', 'net_cents': 100, 'lines': <Object?>[]},
  'documents': const {'purchase_order': 'o1'},
  ...more,
});

/// A purchase order wanted on 30 December, with what the seller says of it and of its [lines].
PurchaseOrder _order({String? ships, List<Map<String, Object?>> lines = const [{}]}) => PurchaseOrder.fromJson({
  'id': 'o1', 'reference': '2026-0004', 'supplier_id': 's1', 'supplier_name': 'Boismont', 'state': 'sent',
  'currency': 'EUR', 'revision': 1, 'expected_on': '2026-12-30', 'seller_ships_on': ?ships,
  'lines': [
    for (final (i, l) in lines.indexed)
      {'line_no': i + 1, 'description': 'Mat', 'quantity': 5, 'unit_price_cents': 100, ...l},
  ],
});

/// What the server sends once 3 of 5 left and one of an earlier delivery came back.
const _shipment = {
  'ships_on': '2027-01-04',
  'lines': [
    {'id': 'l1', 'line_no': 1, 'ships_on': '2027-01-06', 'shipped': '3', 'on_the_way': '3', 'proposed': '2.5'},
  ],
  'deliveries': [
    {
      'number': 1, 'delivered_on': '2026-12-26', 'carrier_name': 'DHL', 'tracking_code': 'JD01', 'left_out': 2,
      'lines': [{'id': 'l1', 'line_no': 1, 'quantity': '3', 'taken_back': '1'}],
    },
    {'number': 2, 'delivered_on': '2026-12-27', 'taken_back': true, 'lines': <Object?>[]},
  ],
};

void main() {
  test('the row says what the seller ships: days, deliveries, what came back and what a receipt proposes', () {
    final said = _row({'shipment': _shipment}).shipment!;
    expect(said.shipsOn, DateTime(2027, 1, 4));
    final line = said.lines.single;
    expect((line.lineNo, line.shipsOn), (1, DateTime(2027, 1, 6)));
    expect([line.shipped.text, line.onTheWay.text, line.proposed.text], ['3', '3', '2.5']);
    final [first, second] = said.deliveries;
    expect((first.number, first.deliveredOn, first.carrier, first.trackingCode), (1, DateTime(2026, 12, 26), 'DHL', 'JD01'));
    expect((first.leftOut, first.takenBack), (2, false));
    expect((first.lines.single.quantity.text, first.lines.single.takenBack.text), ('3', '1'));
    expect((second.carrier, second.trackingCode, second.leftOut, second.takenBack), ('', '', 0, true));
    expect({for (final e in said.proposed.entries) e.key: e.value.text}, {1: '2.5'});
  });

  test('without a word of the seller, and on an older server, there is no shipment', () {
    expect(_row(const {}).shipment, isNull);
    expect(_row({'shipment': null}).shipment, isNull);
  });

  test('a seller that only said its days proposes nothing to a receipt', () {
    final said = _row({
      'shipment': {
        'ships_on': '2027-01-04',
        'lines': [{'id': 'l1', 'line_no': 1, 'shipped': '0', 'on_the_way': '0', 'proposed': '0'}],
        'deliveries': <Object?>[],
      },
    }).shipment!;
    expect(said.proposed, isEmpty);
  });

  test('the order of a document is the one that stands, before one that has ended', () {
    final ended = _row({'id': 'old', 'state': 'ended'}), stands = _row(const {});
    expect(counterpartOf([ended, stands], CounterpartKind.purchaseOrder, 'o1'), same(stands));
    expect(counterpartOf([ended], CounterpartKind.purchaseOrder, 'o1'), same(ended));
    expect(counterpartOf([stands], CounterpartKind.purchaseOrder, 'o2'), isNull);
    expect(counterpartOf(null, CounterpartKind.purchaseOrder, 'o1'), isNull);
  });

  group('an order is expected', () {
    final wanted = DateTime(2026, 12, 30);

    test('on the day it is wanted while the seller said none, also on an older server', () {
      final order = _order();
      expect((order.sellerShipsOn, order.lines.single.sellerShipsOn), (null, null));
      expect((order.expectedDay, order.expectedDayOf(order.lines.single)), (wanted, wanted));
    });

    test('on the day the seller ships it; the wanted day stays', () {
      final order = _order(ships: '2027-01-04');
      expect((order.expectedDay, order.expectedOn), (DateTime(2027, 1, 4), wanted));
      expect(order.expectedDayOf(order.lines.single), DateTime(2027, 1, 4));
    });

    test('on the first day of the lines still to come where the seller said days per line', () {
      final order = _order(lines: [
        {'seller_ships_on': '2026-12-28', 'received_quantity': '5'},
        {'seller_ships_on': '2027-01-08'},
        {'seller_ships_on': '2027-01-06'},
      ]);
      expect(order.expectedDay, DateTime(2027, 1, 6));
      expect(order.expectedDayOf(order.lines[1]), DateTime(2027, 1, 8));
    });

    test('on the same day while the app is filmed', () {
      expect(recordingPurchaseOrder(_order(ships: '2027-01-04'), const {}).expectedDay, DateTime(2027, 1, 4));
    });
  });
}
