// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A delivery charge falls due with the goods it goes with: the app answers what 1461_charge_due_with_goods.sql answers.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';

/// Goods of 100.00 net delivered on [day].
InvoiceLine _goods(String day) => dueLine('goods', 12000, 20, day);

/// A charge of 10.00 net that froze 9 January, a day that is not that of the goods.
InvoiceLine _charge(String? goesWith, {int gross = 1200}) => dueLine('general', gross, 20, '2027-01-09',
    charge: goesWith == null ? null : {'code': 'PORT', 'with': goesWith});

/// The tax that falls due with the goods of [invoice], by day.
List<(DateTime, int)> _due(Invoice invoice) =>
    [for (final d in invoice.goodsDue(DateTime(2026, 12, 29))) (d.on, d.grossCents - d.netCents)];

void main() {
  test('the charge falls due with the goods, in the return and in the books', () {
    final invoice = dueInvoice('PORT', DateTime(2026, 12, 29), [_goods('2026-12-29'), _charge('goods')]);
    expect(_due(invoice), [(DateTime(2026, 12, 29), 2200)]);
    expect(invoice.deliveryVatOf(20, 'S'), 2200);
  });

  test('it takes the last day of goods delivered on two days, never its own', () {
    final invoice = dueInvoice('DAYS', DateTime(2026, 12, 29), [_goods('2026-12-20'), _goods('2026-12-23'), _charge('goods')]);
    expect(_due(invoice), [(DateTime(2026, 12, 20), 2000), (DateTime(2026, 12, 23), 2200)]);
  });

  test('a service of its own, and a charge of an invoice issued before, wait for the money', () {
    for (final goesWith in ['service', null]) {
      final invoice = dueInvoice('ALONE', DateTime(2026, 12, 29), [_goods('2026-12-29'), _charge(goesWith)]);
      expect(_due(invoice), [(DateTime(2026, 12, 29), 2000)], reason: '$goesWith');
      expect(invoice.deliveryVatOf(20, 'S'), 2000, reason: '$goesWith');
    }
  });

  test('a credit note is due when it is issued, its charge with it', () {
    final credit = dueInvoice('CREDIT', DateTime(2026, 12, 29),
        [dueLine('goods', -12000, 20, '2026-12-05'), _charge('goods', gross: -1200)], credits: 'PORT');
    expect(_due(credit), [(DateTime(2026, 12, 29), -2200)]);
  });

  test('a seller with one rule for goods and services dates nothing apart', () {
    final invoice = dueInvoice('ONE', DateTime(2026, 12, 29), [_goods('2026-12-29'), _charge('goods')], legal: oneRule);
    expect(_due(invoice), isEmpty);
  });

  test('beside nothing but materials of work on a building abroad it goes with no goods', () {
    final materials = dueLine('goods', 10000, 0, '2026-12-29', abroad: 'BE');
    final invoice = dueInvoice('ABROAD', DateTime(2026, 12, 29), [materials, _charge('goods')]);
    expect(_due(invoice), isEmpty);
    expect(invoice.deliveryVatOf(20, 'S'), 0);
    expect(invoice.supplies, isNot(InvoiceSupplies.goods));
    // other goods beside them: it goes with those
    final both = dueInvoice('BOTH', DateTime(2026, 12, 29), [materials, _goods('2026-12-20'), _charge('goods')]);
    expect(_due(both), [(DateTime(2026, 12, 20), 2200)]);
    expect(both.deliveryVatOf(20, 'S'), 2200);
  });

  test('a credit note of the charge alone keeps what its line says', () {
    final credit = dueInvoice('ALONE-CN', DateTime(2027, 2, 2), [_charge('goods', gross: -1200)], credits: 'PORT');
    expect(_due(credit), [(DateTime(2026, 12, 29), -200)], reason: 'the day it is issued');
    expect(credit.supplies, InvoiceSupplies.goods);
  });

  test('the line keeps what it says of the charge when it is written again', () {
    final line = _charge('goods');
    expect(line.exactFacts!.toJson()['charge'], {'code': 'PORT', 'with': 'goods'});
    expect(_charge(null).exactFacts!.toJson().containsKey('charge'), isFalse);
  });

  test('an invoice of goods and their charge supplies goods; the charge itself is never goods to deliver', () {
    expect(_charge('goods').supplies, InvoiceSupplies.goods);
    expect(_charge('service').supplies, isNot(InvoiceSupplies.goods));
    expect(_charge('goods').sellsGoods, isFalse);
  });
}
