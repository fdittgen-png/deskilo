// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the goods of a quote or an order go while its form is filled in, and what can be said of them: the same choices the
// server makes when it copies the addresses.
import 'package:deskilo/features/money/domain/customer_address.dart';
import 'package:deskilo/features/money/domain/document_handover.dart';
import 'package:deskilo/features/money/domain/goods_abroad.dart';
import 'package:deskilo/features/money/domain/goods_going.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:flutter_test/flutter_test.dart';

/// The facts of a customer in [country] of a business in France whose goods leave [from].
GoodsAbroadFacts _facts({String country = 'FR', String from = 'FR'}) => GoodsAbroadFacts.of({
  'customer_country': country, 'country_by': 'business', 'country_may': true, 'address_may': true,
  'treatment': 'auto', 'seller_country': 'FR', 'from_country': from,
})!;

CustomerAddress _saved(String id, String country, {bool first = false, bool archived = false}) => CustomerAddress(
  id: id, subjectId: 's', archived: archived,
  draft: CustomerAddressDraft(label: id, street: '1 rue', countryCode: country, defaultForDelivery: first),
);

/// A goods line that says its own [address], or none.
StandaloneLine _goods([HandoverAddress? address]) => const StandaloneLine(
  description: 'Mugs', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '1',
  supply: 'goods', itemId: 'mugs',
).withDeliveryAddress(address);

/// The header's address [delivery] as the server wrote it.
DocumentHandover _taken(Map<String, Object?> delivery) =>
    DocumentHandover.of({'delivery_mode': 'delivered', 'addresses': {'delivery': delivery}});

/// The answer for [lines] delivered as [handover] says.
GoodsAbroad _answer(
  List<StandaloneLine> lines, {
  DocumentHandover handover = const DocumentHandover(),
  DeliveryMode mode = DeliveryMode.delivered,
  List<CustomerAddress> addresses = const [],
  GoodsAbroadFacts? facts,
  List<GoodsHomeVatSaid> said = const [],
}) {
  final known = facts ?? _facts();
  return known.ofForm(
    goodsGoing(lines, handover: handover, mode: mode, addresses: addresses, facts: known),
    said: said,
    codeOf: (code) => code == 'GR' ? 'EL' : code,
  );
}

void main() {
  test('with no address chosen the goods go to the one marked for deliveries, else to the customer', () {
    expect(_answer([_goods()], addresses: [_saved('b', 'DE', first: true)]).waysOpen, {(from: 'FR', to: 'DE')});
    expect(_answer([_goods()], addresses: [_saved('b', 'DE', first: true, archived: true)]).ok, isTrue);
    expect(_answer([_goods()], addresses: [_saved('b', 'DE')]).ok, isTrue);
  });

  test('goods that are handed over stay where they are, whatever address the document still holds', () {
    final handover = const DocumentHandover().withAddress('b').withMode(DeliveryMode.pickup);
    expect(_answer([_goods()], handover: handover, mode: DeliveryMode.pickup, addresses: [_saved('b', 'DE')]).ok, isTrue);
  });

  test('a line that says its own address goes there, and the others with the document', () {
    final answer = _answer(
      [_goods(const HandoverAddress(addressId: 'i')), _goods()],
      handover: const DocumentHandover().withAddress('b'),
      addresses: [_saved('b', 'DE'), _saved('i', 'IT')],
    );
    expect(answer.waysOpen, {(from: 'FR', to: 'IT'), (from: 'FR', to: 'DE')});
  });

  test('a country the server filled in is read again; one that was copied stands', () {
    final copy = {'source': 'saved', 'address_id': 'b', 'street': '1 rue', 'country_code': 'FR'};
    expect(_answer([_goods()], handover: _taken(copy), addresses: [_saved('b', 'DE')]).ok, isTrue);
    final assumed = _taken({...copy, 'country_assumed': true});
    expect(_answer([_goods()], handover: assumed, addresses: [_saved('b', '')]).addressesOpen, {'b'});
    expect(_answer([_goods()], handover: assumed, addresses: [_saved('b', 'DE')]).waysOpen, {(from: 'FR', to: 'DE')});
  });

  test('an address that is not the customer\'s allows nothing and is not taken for one without a country', () {
    final answer = _answer([_goods()], handover: const DocumentHandover().withAddress('other'), addresses: [_saved('b', 'DE')]);
    expect(answer.has(GoodsAbroadAnswer.unknown), isTrue);
    expect(answer.addressesOpen, isEmpty);
    expect(answer.ok, isFalse);
  });

  test('a way somebody confirmed is not asked again, also under the other code of its country', () {
    const said = (from: 'FR', to: 'EL', sender: GoodsSender.business, reason: 'Fair', on: null, by: 'Ada');
    final to = const DocumentHandover().withAddress('g');
    expect(_answer([_goods()], handover: to, addresses: [_saved('g', 'GR')], said: [said]).ok, isTrue);
    expect(_answer([_goods()], handover: to, addresses: [_saved('g', 'IT')], said: [said]).waysOpen, {(from: 'FR', to: 'IT')});
  });

  test('goods that leave another country are asked about although they are handed over', () {
    expect(_answer([_goods()], mode: DeliveryMode.counter, facts: _facts(from: 'DE')).waysOpen, {(from: 'DE', to: 'DE')});
  });
}
