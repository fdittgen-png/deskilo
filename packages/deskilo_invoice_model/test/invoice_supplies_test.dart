// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice bills: every kind of line, and what the lines say together.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:test/test.dart';

import 'support/deposit_documents.dart';

/// A line without commercial facts, of [kind].
InvoiceLine _plain(String kind, {int cents = 1200}) => InvoiceLine(kind: kind, label: 'a line', amountCents: cents);

/// A commercial line with [facts] over those of a piece of goods.
InvoiceLine _facts(Map<String, Object?> facts) => InvoiceLine(
  kind: 'service',
  label: 'a line',
  amountCents: 1200,
  commercial: commercialLineFromSnapshot({...commercialJson('l1', (rate: 20, net: 1000, tax: 200)), ...facts}),
);

/// What a document of [lines] bills.
InvoiceSupplies _of(List<InvoiceLine> lines) => depositDocument('i', 'F-1', const []).copyWith(lines: lines).supplies;

void main() {
  final goods = _facts({'supply': 'goods'});
  final service = _facts({'supply': 'property'});
  final typed = _facts({'supply': 'general'});

  test('a line without commercial facts, by its kind', () {
    for (final kind in ['subscription', 'overage', 'accessories', 'level', 'office', 'desk', 'package']) {
      expect(_plain(kind).supplies, InvoiceSupplies.services, reason: kind);
    }
    for (final kind in ['payment', 'expense', 'adjustment']) {
      expect(_plain(kind).supplies, isNull, reason: kind);
    }
    for (final kind in ['service', '', 'settled_invoice', 'a word of a newer server']) {
      expect(_plain(kind).supplies, InvoiceSupplies.unknown, reason: kind);
    }
  });

  test('a commercial line, by what it supplies', () {
    expect(goods.supplies, InvoiceSupplies.goods);
    expect(service.supplies, InvoiceSupplies.services);
    expect(typed.supplies, InvoiceSupplies.unknown);
    expect(_facts({'supply': 'general', 'reservation_charge_id': 'r1'}).supplies, InvoiceSupplies.services);
  });

  test('what a line says it sells comes first, on a line of the month and on a commercial one', () {
    for (final (word, said) in [('goods', InvoiceSupplies.goods), ('service', InvoiceSupplies.services), ('a newer word', InvoiceSupplies.unknown)]) {
      expect(_plain('service').copyWith(sells: word).supplies, said, reason: word);
      expect(_facts({'supply': 'general', 'sells': word}).supplies, said, reason: word);
      expect(_facts({'version': 99, 'sells': word}).supplies, said, reason: 'not interpreted, $word');
    }
    expect(_of([_facts({'supply': 'general', 'sells': 'goods'}), service]), InvoiceSupplies.both);
    expect(_plain('payment', cents: -500).copyWith(sells: 'goods').supplies, isNull, reason: 'money sells nothing');
  });

  test('the word is kept by the snapshot of a line and absent where nobody said it', () {
    Map<String, Object?> kept(Map<String, Object?> facts) => (_facts(facts).commercial! as CommercialLineV1).toJson();
    expect(kept({'sells': 'goods'})['sells'], 'goods');
    expect([for (final facts in [<String, Object?>{}, {'sells': null}]) kept(facts).containsKey('sells')], [false, false]);
  });

  test('a commercial line this app cannot interpret is read from its raw facts', () {
    InvoiceLine unread(Map<String, Object?> facts) => _facts({...facts, 'version': 2});
    expect(unread({}).unsupportedFacts, isNotNull);
    expect(unread({'supply': 'goods'}).supplies, InvoiceSupplies.goods);
    expect(unread({'supply': 'property'}).supplies, InvoiceSupplies.services);
    expect(unread({'supply': 'general'}).supplies, InvoiceSupplies.unknown);
    expect(unread({'supply': 'general', 'reservation_charge_id': 'r1'}).supplies, InvoiceSupplies.services);
    expect(_facts({'supply': 'a new word'}).supplies, InvoiceSupplies.unknown);
  });

  test('a deposit is for what it was asked for, whatever the line itself supplies', () {
    for (final role in ['asked', 'deducted']) {
      InvoiceLine deposit(String? what) => _facts({
        'supply': 'general',
        'deposit': {'role': role, 'for': ?what},
      });
      expect(deposit('goods').supplies, InvoiceSupplies.goods, reason: role);
      expect(deposit('service').supplies, InvoiceSupplies.services, reason: role);
      expect(deposit(null).supplies, InvoiceSupplies.unknown, reason: role);
    }
    expect(_facts({'deposit': {'role': 'given', 'for': 'service'}}).supplies, InvoiceSupplies.goods, reason: 'no deposit');
    final deposit = depositInvoice(oneRateDeposit);
    expect(deposit.supplies, InvoiceSupplies.goods);
    expect(deposit.lines.single.dueAtDelivery, isFalse, reason: 'another question');
  });

  test('the lines together', () {
    expect(_of([goods, goods]), InvoiceSupplies.goods);
    expect(_of([service, _plain('desk')]), InvoiceSupplies.services);
    expect(_of([goods, service]), InvoiceSupplies.both);
    for (final others in [[goods], [service], [goods, service]]) {
      expect(_of([...others, _plain('payment', cents: -500), _plain('adjustment')]), _of(others));
      expect(_of([...others, typed]), InvoiceSupplies.unknown);
      expect(_of([...others, _plain('service')]), InvoiceSupplies.unknown);
    }
  });

  test('no line that counts: not known; a line of nothing counts', () {
    expect(_of(const []), InvoiceSupplies.unknown);
    expect(_of([_plain('payment', cents: -500), _plain('adjustment')]), InvoiceSupplies.unknown);
    expect(_of([goods, _plain('desk', cents: 0)]), InvoiceSupplies.both);
  });

  test('a credit note bills what it takes back', () {
    final sold = finalInvoice(oneRateGoods, oneRateDeposit);
    expect([sold.supplies, creditNoteOf(sold).supplies], [InvoiceSupplies.goods, InvoiceSupplies.goods]);
  });
}
