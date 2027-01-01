// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What goods put away at the price of their order cost in the Demo: that price and the VAT the business cannot deduct, as
// the server works it out. The amounts are those of 938_cost_with_vat.sql: 12 bags at 6.35 and 4.19 of VAT.
import 'package:deskilo/core/demo/data/demo_goods_cost.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// A lot of coffee put away from the order.
DemoOrderGoods _lot(String id, int net, {double? rate, int each = 635}) => (
  movementId: id,
  orderId: 'order',
  lineNo: 1,
  itemId: 'coffee',
  lotId: null,
  quantity: ExactQuantity.parse('$net').scaled(1, each, round: true).value!,
  netMinor: net,
  orderMinor: net,
  unit: 'piece',
  unitPriceMinor: each,
  ratePercent: rate,
);

/// A bill, or a credit note of the bill [of], over coffee.
PurchaseDetail _paper(String id, int net, int vat, int? deducts, {String? of, String? item = 'coffee', String kind = 'stock'}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: of == null ? PurchaseKind.bill : PurchaseKind.creditNote,
    state: PurchaseState.approved,
    category: '',
    reference: id,
    currency: 'EUR',
    grossCents: net + vat,
  ),
  revision: 1,
  sources: const [],
  originalDocumentId: of,
  lines: [
    PurchaseLine(
      lineNo: 1,
      description: 'Coffee',
      serviceId: item,
      quantity: 12,
      unit: 'piece',
      netCents: net,
      taxCents: vat,
      grossCents: net + vat,
      recoverableTaxCents: deducts,
      recognitionKind: kind,
    ),
  ],
);

/// What each of [goods] costs with the papers [documents], all of them of the order.
List<int?> _costs(List<DemoOrderGoods> goods, List<PurchaseDetail> documents, {bool deductsVat = true}) {
  final cost = DemoGoodsCost(
    goods: goods,
    documents: documents,
    orderOf: {for (final d in documents) d.summary.id: 'order'},
    deductsVat: deductsVat,
    sentBack: (_) => ExactQuantity.zero,
  );
  return [for (final g in goods) cost.of(g.movementId)?.totalMinor];
}

void main() {
  test('the bill adds what cannot be deducted of its VAT: all of it, a part, or nothing', () {
    expect(_costs([_lot('a', 7620)], const []), [7620]);
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, 0)]), [8039]);
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, 210)]), [7829]);
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, 419)]), [7620]);
  });

  test('the rate on the order counts where no VAT is deducted, until a bill says more', () {
    expect(_costs([_lot('a', 7620, rate: 5.5)], const [], deductsVat: false), [8039]);
    expect(_costs([_lot('a', 7620, rate: 5.5)], const []), [7620]);
    expect(_costs([_lot('a', 7620, rate: 5.5)], [_paper('b', 7620, 400, 0)], deductsVat: false), [8020]);
  });

  test('a price that has the VAT in it already, as a business without VAT enters it, does not get it twice', () {
    expect(_costs([_lot('a', 8040, each: 670)], [_paper('b', 7620, 419, 0)], deductsVat: false), [8040]);
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, 0)], deductsVat: false), [8039], reason: 'the bill shows this price before VAT');
  });

  test('several lots of one bill share its VAT, and none is lost or made', () {
    expect(_costs([_lot('a', 3175), _lot('b', 4445)], [_paper('b', 7620, 419, 0)]), [3350, 4689]);
    final thirds = _costs([_lot('a', 333), _lot('b', 333), _lot('c', 333)], [_paper('b', 999, 55, 0)]);
    expect(thirds.fold(0, (sum, c) => sum + c!), 999 + 55);
  });

  test('a bill that is withdrawn or credited in full takes its VAT back; a part credited leaves it', () {
    final bill = _paper('b', 7620, 419, 0);
    expect(_costs([_lot('a', 7620)], [bill, _paper('c', 7620, 419, 0, of: 'b')]), [7620]);
    expect(_costs([_lot('a', 7620)], [bill, _paper('c', 1905, 105, 0, of: 'b')]), [8039]);
  });

  test('what a bill does not say is not guessed: no item, no share said, an advance', () {
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, 0, item: null)]), [7620]);
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, null)]), [7620]);
    expect(_costs([_lot('a', 7620)], [_paper('b', 7620, 419, 0, kind: 'prepayment')]), [7620]);
  });

  test('the price of an order in another currency is taken at the rate that was said', () {
    expect(demoOrderPriceMinor(ExactQuantity.parse('12'), 635), 7620);
    expect(demoOrderPriceMinor(ExactQuantity.parse('12'), 635, rate: '0.5'), 3810);
    expect(demoOrderPriceMinor(ExactQuantity.parse('12'), 635, rate: 'x'), isNull);
  });

  test('goods are worth the amount before VAT: the VAT leaves a price that has it, in the one rounding at the end', () {
    int? worth(String quantity, int each, {String? rate}) =>
        demoOrderPriceMinor(ExactQuantity.parse(quantity), each, rate: rate, vatInPrice: 20);
    expect(worth('2', 17000), 28333);
    expect(worth('3', 1), 3, reason: '2.5 cents, half away from zero, and not three prices of 1 cent each');
    expect(worth('2', 17000, rate: '0.5'), 14167);
  });
}
