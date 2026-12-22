// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's discount on an order follows the server's rules: it is taken off the list price in place of the customer's
// agreement, rounded half up to the cent, once through every save, amendment and confirmation; typed prices stay; its
// shape and the business's maximum are judged at the save and at the confirmation.
import 'package:deskilo/core/demo/data/demo_line_prices.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = demoFirstSpaceId;
final _today = DateTime(2026, 11, 21);

/// One item, the mugs, sold by the piece at [list], with 8.50 agreed with the customer c-1.
class _Sources implements DemoPriceSources {
  int list = 1000;

  @override
  String get currency => 'EUR';
  @override
  DateTime get today => _today;
  @override
  bool get negotiationsOn => true;
  @override
  bool get promotionsOn => true;

  @override
  DemoCataloguePrice? catalogue(String itemId) => itemId == 'mugs' ? (listCents: list, promoCents: null) : null;
  @override
  DemoDealPrice? dealOf(String memberId, String itemId) => (validFrom: DateTime(2026), percent: null, itemCents: 850);
  @override
  Future<DemoSoldAs?> soldAs(String workspaceId, String itemId, {required String unit, String? variantId}) async =>
      (ownCents: null, inUnit: (int cents, {required bool own}) => cents);
}

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '1',
  unitCode: 'piece',
  unitLabel: 'pc',
  unitPrice: '',
  itemId: 'mugs',
  supply: 'goods',
  price: LinePrice.none,
);

/// A line that sells nothing of the catalogue.
const _delivery = StandaloneLine(description: 'Delivery', quantity: '1', unitCode: 'job', unitLabel: 'job', unitPrice: '6');

void main() {
  late _Sources sources;
  late FakeCustomerOrderRepository orders;
  late String id;

  Future<OrderRevision> draft() async => (await orders.orderById(_ws, id)).draft!;

  /// Saves the open draft with [discount] (null: the save names none) and its lines, or those [change] makes of them.
  Future<void> save(String? discount, [List<StandaloneLine> Function(List<StandaloneLine> lines)? change]) async {
    final d = await draft();
    await orders.saveDraft(
      _ws,
      input: OrderDraftInput(
        subjectId: 'c-1',
        lines: change?.call(d.lines) ?? d.lines,
        orderedOn: _today,
        header: discount == null ? null : const CustomerOrderHeader().withDiscount(discount),
      ),
      orderId: id,
      expectedVersion: d.draftVersion,
    );
  }

  /// The lines of the open draft, as price, source and percentage.
  Future<List<(String, LinePriceSource?, String?)>> prices() async => [
    for (final l in (await draft()).lines) (l.unitPrice, l.price?.source, l.price?.discountPercent),
  ];

  Future<void> confirm() async {
    final d = await draft();
    await orders.confirm(_ws, id, revision: d.revision, version: d.draftVersion);
  }

  /// The refusal of [body]: its kind and what it names, joined.
  Future<(OrderRefusalKind, String)> refused(Future<void> Function() body) async {
    try {
      await body();
    } on OrderRefusal catch (e) {
      return (e.kind, e.missing.join(', '));
    }
    fail('nothing was refused');
  }

  (String, LinePriceSource, String?) off(String price, String percent) => (price, LinePriceSource.orderDiscount, percent);
  const typed = ('7', LinePriceSource.manual, null);
  const none = ('6', LinePriceSource.none, null);
  const agreed = ('8.5', LinePriceSource.negotiatedPrice, null);

  setUp(() async {
    sources = _Sources();
    orders = FakeCustomerOrderRepository(clock: () => _today)..linePrices = DemoLinePrices(sources);
    final saved = await orders.saveDraft(
      _ws,
      input: OrderDraftInput(
        subjectId: 'c-1',
        lines: [_mugs, _mugs.copyWith(unitPrice: '7').withPrice(LinePrice.manual), _delivery],
        orderedOn: _today,
        header: const CustomerOrderHeader().withDiscount('5'),
      ),
    );
    id = saved.orderId;
  });

  test('stands in place of the agreed price, once, and leaves typed prices and other lines alone', () async {
    expect(await prices(), [off('9.5', '5'), typed, none]);
    expect((await draft()).lines.first.price?.negotiatedUnitPrice, '8.5');
    await save('5');
    await save(null);
    expect(await prices(), [off('9.5', '5'), typed, none]);
    expect((await draft()).header.discountPercent, '5', reason: 'a save that names none keeps the stored one');
    await save('20');
    expect(await prices(), [off('8', '20'), typed, none]);
    await save('');
    expect(await prices(), [agreed, typed, none]);
  });

  test('rounds half a cent up', () async {
    for (final (list, percent, price) in [(999, '12.5', '8.74'), (1005, '5', '9.55'), (333, '50', '1.67'), (1000, '100', '0')]) {
      sources.list = list;
      await save('1');
      await save(percent);
      expect((await prices()).first, off(price, percent));
    }
  });

  test('an amendment keeps the confirmed price while the discount stays, and is priced again when it changes', () async {
    await confirm();
    sources.list = 1200;
    await orders.amend(_ws, id);
    await save('5', (l) => [...l, _mugs]);
    expect(await prices(), [off('9.5', '5'), typed, none, off('11.4', '5')]);
    expect((await draft()).acceptedLines, contains((await draft()).lines.first.lineId));
    await save('10');
    expect(await prices(), [off('10.8', '10'), typed, none, off('10.8', '10')]);
    await confirm();
    await orders.amend(_ws, id);
    await save(null);
    expect((await prices()).first, off('10.8', '10'), reason: 'not taken off again');
    await save('');
    expect(await prices(), [agreed, typed, none, agreed]);
  });

  test('two percentages that give one price stay two', () async {
    await confirm();
    await orders.amend(_ws, id);
    await save('5.01');
    await save('5.01');
    expect((await prices()).first, off('9.5', '5.01'));
  });

  test('the confirmation compares the discounted prices', () async {
    sources.list = 1200;
    expect(await refused(confirm), (OrderRefusalKind.pricesChanged, 'line_1_unit_price:9.5:11.4'));
  });

  test('no discount but 0 to 100, and none above the maximum except the confirmed one', () async {
    for (final wrong in ['-1', '100.01', '5.123', 'five']) {
      expect(await refused(() => save(wrong)), (OrderRefusalKind.incomplete, 'discount_percent'), reason: wrong);
    }
    await confirm();
    orders.discountMost = () => 4;
    await orders.amend(_ws, id);
    await save('5');
    expect(await refused(() => save('5.5')), (OrderRefusalKind.discountTooHigh, 'discount_percent:4'));
    await save('4');
    orders.discountMost = () => 3;
    expect(await refused(confirm), (OrderRefusalKind.discountTooHigh, 'discount_percent:3'));
  });
}
