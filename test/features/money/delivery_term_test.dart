// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term of a quote or an order: the app names the terms the server names, each with the same senders, keeps one
// it does not know, and takes one away only when somebody does.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_document_handover.dart';
import 'package:deskilo/features/money/domain/delivery_term.dart';
import 'package:deskilo/features/money/domain/document_handover.dart';
import 'package:deskilo/features/money/domain/goods_abroad.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rules of a Demo space that delivers goods; no customer has an address.
final _rules = DemoDocumentHandover(
  goodsDelivered: () => true,
  businessMode: () => DeliveryMode.pickup,
  addressesOf: (_, _, {addressId, own = false}) => (addresses: null, refused: false),
);

/// The header a Demo document keeps when it is saved with the term [term], or the name of what is refused.
Object? _kept(Object? term) {
  try {
    return _rules.stored('ws-1', 'm-1', {'delivery_mode': 'pickup', 'delivery_term': term},
        refuse: (fact) => throw FormatException(fact))['delivery_term'];
  } on FormatException catch (refusal) {
    return refusal.message;
  }
}

void main() {
  test('the app names the terms of the server, each with the same senders', () {
    final sql = File('supabase/schema/functions/delivery_terms.sql').readAsStringSync();
    final server = jsonDecode(RegExp(r"select '(\{.*?\})'::jsonb", dotAll: true).firstMatch(sql)![1]!) as Map<String, Object?>;
    expect({for (final c in DeliveryTermCode.values) c.wire: [for (final s in c.senders) s.wire]}, server);
  });

  test('a term that names one sender proposes it, one that leaves two open proposes none', () {
    expect(const DeliveryTerm(code: 'EXW', place: 'Hamburg').sender, GoodsSender.customer);
    expect(const DeliveryTerm(code: 'FCA', place: 'Hamburg').sender, GoodsSender.carrierCustomer);
    expect(const DeliveryTerm(code: 'DAP', place: 'Lyon').sender, isNull);
    expect(const DeliveryTerm(code: 'XYZ', place: 'Lyon').sender, isNull);
  });

  test('a term changes no answer about the goods', () {
    GoodsAbroad read(Map<String, Object?> more) => GoodsAbroad.of({
      'lines': [{'from': 'FR', 'to': 'DE', 'answer': 'home_vat'}],
      ...more,
    })!;
    final named = read({'term': {'code': 'EXW', 'place': 'Hamburg', 'senders': ['customer']}});
    expect((named.term?.text, named.ok), ('EXW Hamburg', false));
    expect(named.waysOpen, read(const {}).waysOpen);
    expect(read(const {}).term, isNull);
  });

  test('a save names the term only when the document held or lost one', () {
    const without = DocumentHandover({'delivery_mode': 'pickup'});
    expect(without.toWire().containsKey(DocumentHandover.termKey), isFalse);
    final named = without.withTerm(const DeliveryTerm(code: 'DAP', place: ' Lyon '));
    expect(named.toWire()[DocumentHandover.termKey], {'code': 'DAP', 'place': 'Lyon'});
    expect(named.withMode(DeliveryMode.counter).term?.text, 'DAP Lyon');
    expect(named.withTerm(null).toWire(), containsPair(DocumentHandover.termKey, null));
    // a code of a later server is shown and sent back as it was read
    expect(DocumentHandover.of(const {'delivery_term': {'code': 'NEW', 'place': 'Lyon'}}).term?.text, 'NEW Lyon');
  });

  test('the Demo refuses the terms the server refuses, by the same names', () {
    expect(_kept({'code': 'DAP', 'place': ' Lyon '}), {'code': 'DAP', 'place': 'Lyon'});
    expect(_kept({'code': 'DAP', 'place': '  '}), 'delivery_term_place');
    expect(_kept({'code': 'DAP', 'place': 'x' * 81}), 'delivery_term_place');
    expect(_kept({'code': 'DAP', 'place': 'Lyon\nParis'}), 'delivery_term_place');
    expect(_kept({'code': 'DAT', 'place': 'Lyon'}), 'delivery_term_code');
    expect(_kept('DAP Lyon'), 'delivery_term');
    expect(_kept(null), isNull);
  });
}
