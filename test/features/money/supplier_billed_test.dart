// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier's latest bills say of its next order: what an item was last paid, and the VAT it is charged under.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:flutter_test/flutter_test.dart';

PurchaseLine _line({String? item, int? net, double quantity = 1, String unit = '', double? rate}) =>
    PurchaseLine(lineNo: 1, description: 'x', grossCents: 0, serviceId: item, netCents: net, quantity: quantity, unit: unit, taxRatePercent: rate);

SupplierBilled _billed(List<List<PurchaseLine>> bills) =>
    SupplierBilled([for (final (i, lines) in bills.indexed) (day: DateTime(2026, 12, 22 - i), currency: 'EUR', lines: lines)]);

void main() {
  test('the newest bill that names the item with a net amount says what a unit was paid', () {
    final billed = _billed([
      [_line(item: 'beer'), _line(item: 'wine', net: 700)],
      [_line(item: 'beer', net: 43000, quantity: 2, unit: 'keg')],
    ]);
    expect(billed.lastPaid('beer', 'keg'), (unitNetCents: 21500, currency: 'EUR', day: DateTime(2026, 12, 21)));
    expect(billed.lastPaid('beer', 'piece'), isNull, reason: 'the price of a keg is not the price of a piece');
    expect(billed.lastPaid('coffee', 'kg'), isNull);
  });

  test('the item\'s own percent counts before the one of the last bill, and a bill with two says nothing', () {
    expect(_billed([[_line(rate: 20)], [_line(item: 'coffee', rate: 5.5)]]).vatPercentOf('coffee'), 5.5);
    expect(_billed([[_line(rate: 20), _line(rate: 20)]]).vatPercentOf('coffee'), 20);
    expect(_billed([[_line(rate: 20), _line(rate: 5.5)]]).vatPercentOf('coffee'), isNull);
    expect(SupplierBilled.none.vatPercentOf('coffee'), isNull);
  });
}
