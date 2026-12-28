// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a purchase order line still expects when refused goods are sent again: 8 ordered, 5 accepted, 3 refused.
import 'package:deskilo/features/money/domain/purchase_order_line.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

/// The line as the server answers it, with [accepted] in, [refused] refused and [again] of them sent again.
PurchaseOrderLine _line(Object accepted, Object refused, [Object? again]) => PurchaseOrderLine.fromJson({
  'line_no': 1, 'description': 'Desk', 'quantity': 8, 'unit_price_cents': 100,
  'received_quantity': accepted, 'rejected_quantity': refused, 'replaced_quantity': ?again,
});

void main() {
  test('refused goods nobody sends again are not open', () {
    final l = _line(5, 3);
    expect((l.remaining.text, l.refusedForGood.text, l.stillComesAgain.text), ('0', '3', '0'));
  });

  test('refused goods that are sent again are open, and are received like any other', () {
    final l = _line(5, 3, 3);
    expect((l.remaining.text, l.refusedForGood.text, l.stillComesAgain.text), ('3', '0', '3'));
    expect(l.problemOf(ExactQuantity.parse('3'), null), isNull);
    expect(l.problemOf(ExactQuantity.parse('4'), null), isNotNull, reason: 'no more than is open');
  });

  test('of the refused goods only those that do not come again are credited', () {
    final l = _line(5, 3, 1);
    expect((l.refusedForGood.text, l.stillComesAgain.text), ('2', '1'));
    expect(_line(8, 3, 3).stillComesAgain.text, '0', reason: 'they arrived');
  });
}
