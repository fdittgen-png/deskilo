// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps the VAT numbers a customer has in other countries as the server does: one for each country, read from the
// number, each with its own check, and a quote or an order is sold with the one that fits or the one that was chosen.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/vies_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1', _customer = 'c-berlin';

/// Numbers by the Demo's rule: valid ones of two countries, one the service does not answer for, and the first of the record,
/// which is of the seller's own country.
const _german = 'DE100000017', _austrian = 'AT100000114', _silent = 'BE100000210', _first = 'FR12345675001';

const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

/// The Demo with a French business that sells to one in Germany.
class _Bench {
  _Bench() {
    final all = fixture.workspaces.workspaces, at = all.indexWhere((w) => w.id == _ws);
    all[at] = all[at].copyWith(countryCode: 'FR', postalCode: '34120', vatRegime: 'vat_registered');
    customers.seed(_ws, const BillingParty(
      subjectId: _customer, revision: 1, capacity: 'business',
      draft: BillingPartyDraft(
        company: 'Kunde GmbH', street: 'Hauptstr. 1', postalCode: '10115', city: 'Berlin', countryCode: 'DE', vatId: _first,
      ),
    ));
  }

  final fixture = DemoFixture.build();
  late final customers = fixture.stores.home.billingCustomers;
  late final numbers = customers.vatNumbers;
  late final vies = demoViesRepository(fixture);
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// Saves the order [id], or a new one, for mugs that go to the customer, with the number [chosen] in its header.
  Future<CustomerOrder> order({Map<String, Object?> chosen = const {}, CustomerOrder? of}) async {
    final saved = await orders.saveDraft(_ws, orderId: of?.id, expectedVersion: of?.draft?.draftVersion, input: OrderDraftInput(
      subjectId: _customer, lines: const [_mugs],
      header: CustomerOrderHeader({
        'delivery_mode': 'delivered',
        'addresses': const {'delivery': {'source': 'customer'}},
        'goods_way': const {'sender': 'business'},
        ...chosen,
      }),
    ));
    return orders.orderById(_ws, saved.orderId);
  }
}

/// The refusal with [code] and [detail].
Matcher _refused(String code, [String? detail]) =>
    throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => e.details, 'detail', detail));

void main() {
  test('one number for each country, read from the number; the country of the first one has that one only', () async {
    final numbers = _Bench().numbers;
    expect((await numbers.save(_ws, _customer, ' $_german ')).numbers.map((n) => '${n.country} ${n.vatId}'), ['DE $_german']);
    final all = await numbers.save(_ws, _customer, _austrian);
    expect((all.may, all.firstCountry), (true, 'FR'));
    expect(all.numbers.map((n) => n.country), ['AT', 'DE']);
    expect((await numbers.save(_ws, _customer, 'DE100000114')).numbers.map((n) => n.vatId), [_austrian, 'DE100000114']);
    await expectLater(numbers.save(_ws, _customer, '100000017'), _refused(DkCode.dku25, 'country'));
    await expectLater(numbers.save(_ws, _customer, 'FR99999999999'), _refused(DkCode.dku25, 'first'));
    await expectLater(numbers.save(_ws, 'nobody', _german), _refused(DkCode.dku04));
  });

  test('who may not change the customer reads its numbers and changes none', () async {
    final bench = _Bench();
    final kept = await bench.numbers.save(_ws, _customer, _german);
    bench.customers.mayManage = () => false;
    expect((await bench.numbers.numbers(_ws, _customer)).may, isFalse);
    await expectLater(bench.numbers.save(_ws, _customer, _austrian), _refused(DkCode.dkn01));
    await expectLater(bench.numbers.remove(_ws, _customer, kept.numbers.single.id), _refused(DkCode.dkn01));
    expect((await bench.numbers.numbers(_ws, _customer)).numbers, hasLength(1));
  });

  test('each number has its own check, and the first one keeps its own', () async {
    final bench = _Bench();
    await bench.numbers.save(_ws, _customer, _german);
    final all = (await bench.numbers.save(_ws, _customer, _silent)).numbers;
    String idOf(String country) => all.firstWhere((n) => n.country == country).id;
    expect((await bench.vies.checkVies(_ws, _customer, numberId: idOf('DE'))).status, ViesStatus.valid);
    expect((await bench.vies.checkVies(_ws, _customer, numberId: idOf('BE'))).status, ViesStatus.unavailable);
    expect((await bench.vies.fetchViesCheck(_customer)).status, ViesStatus.none);
    expect((await bench.vies.checkVies(_ws, _customer)).vatId, _first);
    final read = (await bench.numbers.numbers(_ws, _customer)).numbers;
    expect(read.map((n) => n.check.status), [ViesStatus.unavailable, ViesStatus.valid]);
    // another number of the country has no answer yet
    final other = await bench.numbers.save(_ws, _customer, 'DE100000114');
    expect(other.numbers.last.check.status, ViesStatus.none);
    await expectLater(bench.vies.checkVies(_ws, _customer, numberId: 'gone'), _refused(DkCode.dku04));
  });

  test('an order takes the number of the country its goods go to, a chosen one instead, and the removed one no more', () async {
    final bench = _Bench();
    final kept = await bench.numbers.save(_ws, _customer, _german);
    await bench.numbers.save(_ws, _customer, _austrian);
    var order = await bench.order();
    expect(order.draft!.goodsAbroad!.sale!.vatId, _german);
    expect(order.draft!.goodsAbroad!.lines.single.missing.map((m) => m.word), ['vat_check']);
    await bench.vies.checkVies(_ws, _customer, numberId: kept.numbers.single.id);
    order = await bench.orders.orderById(_ws, order.id);
    expect(order.draft!.goodsAbroad!.lines.single.answer.word, 'free_union');

    order = await bench.order(of: order, chosen: {'buyer_vat_id': 'at 100000114'});
    expect(order.draftHeader.handover.chosenVatId, _austrian);
    expect(order.draft!.goodsAbroad!.sale!.vatId, _austrian);
    // left out, the choice stays; an empty one takes it away
    order = await bench.order(of: order);
    expect(order.draftHeader.handover.chosenVatId, _austrian);
    order = await bench.order(of: order, chosen: {'buyer_vat_id': null});
    expect((order.draftHeader.handover.chosenVatId, order.draft!.goodsAbroad!.sale!.vatId), (null, _german));

    await bench.numbers.remove(_ws, _customer, kept.numbers.single.id);
    order = await bench.orders.orderById(_ws, order.id);
    expect(order.draft!.goodsAbroad!.sale!.vatId, _first);
  });

  test('a number the customer does not have is refused by name on an order and on a quote', () async {
    final bench = _Bench();
    await expectLater(
      bench.order(chosen: {'buyer_vat_id': _german}),
      throwsA(isA<OrderRefusal>().having((e) => e.missing, 'missing', ['buyer_vat_id'])),
    );
    await expectLater(
      bench.fixture.stores.home.customerQuotes.saveDraft(_ws, input: QuoteDraftInput(
        subjectId: _customer, lines: const [_mugs],
        header: QuoteHeader(handover: DocumentHandover.of(const {'buyer_vat_id': _german})),
      )),
      throwsA(isA<QuoteRefusal>().having((e) => e.missing, 'missing', ['buyer_vat_id'])),
    );
  });

  test('two customers joined: a number goes along unless the other one has that country already', () async {
    final bench = _Bench();
    bench.customers.seed(_ws, const BillingParty(
      subjectId: 'c-other', revision: 1, capacity: 'business', draft: BillingPartyDraft(company: 'Other', vatId: 'AT100000211'),
    ));
    await bench.numbers.save(_ws, _customer, _german);
    await bench.numbers.save(_ws, _customer, _austrian);
    final [austrian, german] = bench.numbers.idsOf(_ws, _customer);
    // the first number of the record counts too
    expect((bench.numbers.hasTwin(_ws, austrian, 'c-other'), bench.numbers.hasTwin(_ws, german, 'c-other')), (true, false));
    bench.numbers.move(_ws, german, 'c-other');
    expect(bench.numbers.stands(_ws, german), _german);
    expect((await bench.numbers.numbers(_ws, 'c-other')).numbers.single.vatId, _german);
    expect((await bench.numbers.numbers(_ws, _customer)).numbers.single.vatId, _austrian);
  });

  test('by itself: the only other country the goods go to decides, else the first number', () {
    const all = [(vatId: _first, country: 'FR'), (vatId: _austrian, country: 'AT'), (vatId: _german, country: 'DE')];
    String sold(List<String> to, {String? chosen}) => vatIdSoldWith(all, chosen: chosen, seller: 'FR', to: to);
    expect(sold(['DE', 'FR', '', 'DE']), _german);
    expect(sold(['DE', 'AT']), _first);
    expect(sold(['FR']), _first);
    expect(sold(['DE'], chosen: 'AT 100000114'), _austrian);
    expect(sold(['DE'], chosen: 'IT100000017'), _german);
    expect(vatIdSoldWith(const [], chosen: null, seller: 'FR', to: ['DE']), '');
  });
}
