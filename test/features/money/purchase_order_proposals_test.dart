// SPDX-License-Identifier: AGPL-3.0-or-later
// #4518, #4521 -- what a purchase order starts from, resolved in one pure place: a typed value, then the article's, then the supplier's,
// then nothing; only an empty entry (or the price and the day still proposed) is filled; a price in another currency than the order's is
// shown, never applied; the currency is the article's, else the supplier's, else the business's.
import 'package:deskilo/features/money/domain/purchase_order_proposals.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:flutter_test/flutter_test.dart';

const _empty = (description: '', unit: '', quantity: null, priceCents: null, priceIsProposed: false);
const _terms = SupplierItemTerms(
  purchaseUnit: 'box',
  description: 'Mug, white, box of 6',
  netPriceCents: 450,
  priceCurrency: 'EUR',
  minOrderQuantity: 10,
  orderMultiple: 6,
  leadDays: 3,
);
const _none = (email: null, contactName: null, leadDays: null, orderCurrency: null);

void main() {
  group('a line', () {
    test('an empty entry starts from the article: description, unit, quantity raised to the minimum and the multiple, price', () {
      final p = proposeLine(entry: _empty, terms: _terms, orderCurrency: 'EUR');
      expect((p.description, p.unit, p.quantity, p.priceCents, p.elsewhere, p.leadDays), ('Mug, white, box of 6', 'box', 12.0, 450, null, 3));
    });

    test('what was typed stays: each entry is filled only where it is empty', () {
      final p = proposeLine(
        entry: (description: 'Mine', unit: 'kg', quantity: 3, priceCents: 999, priceIsProposed: false),
        terms: _terms,
        orderCurrency: 'EUR',
      );
      expect((p.description, p.unit, p.quantity, p.priceCents), (null, null, null, null));
      expect(p.leadDays, 3, reason: 'the days an order takes count whatever the entries hold');
    });

    test('a price still the one proposed before follows the article', () {
      final p = proposeLine(
        entry: (description: '', unit: '', quantity: 1, priceCents: 100, priceIsProposed: true),
        terms: _terms,
        orderCurrency: 'EUR',
      );
      expect(p.priceCents, 450);
    });

    test('a price in another currency than the order\'s is shown and not applied', () {
      final p = proposeLine(
        entry: _empty,
        terms: const SupplierItemTerms(netPriceCents: 1850, priceCurrency: 'CHF'),
        orderCurrency: 'EUR',
      );
      expect((p.priceCents, p.elsewhere), (null, (cents: 1850, currency: 'CHF')));
    });

    test('a price that names no currency reads in the one the supplier\'s orders are placed in, else the business\'s', () {
      const bare = SupplierItemTerms(netPriceCents: 700);
      expect(proposeLine(entry: _empty, terms: bare, orderCurrency: 'EUR').priceCents, 700);
      const swiss = (email: null, contactName: null, leadDays: null, orderCurrency: 'CHF');
      final p = proposeLine(entry: _empty, terms: bare, orderCurrency: 'EUR', supplier: swiss);
      expect((p.priceCents, p.elsewhere), (null, (cents: 700, currency: 'CHF')));
    });

    test('a quantity starts at the minimum, or the multiple alone, or nothing', () {
      double? first(SupplierItemTerms t) => proposeLine(entry: _empty, terms: t, orderCurrency: 'EUR').quantity;
      expect(first(const SupplierItemTerms(minOrderQuantity: 5)), 5);
      expect(first(const SupplierItemTerms(orderMultiple: 4)), 4);
      expect(first(const SupplierItemTerms(minOrderQuantity: 12, orderMultiple: 6)), 12);
      expect(first(const SupplierItemTerms(minOrderQuantity: 0.5, orderMultiple: 2)), 2);
      expect(first(const SupplierItemTerms()), isNull);
    });

    test('an item the supplier does not sell proposes nothing', () {
      expect(proposeLine(entry: _empty, terms: null, orderCurrency: 'EUR'), same(LineProposal.none));
    });
  });

  group('the order', () {
    final today = DateTime(2026, 11, 4);
    const contact = (email: 'ana@acme.test', contactName: 'Ana', leadDays: 5, orderCurrency: null);

    test('the recipient is the preferred contact\'s e-mail where none was typed; the expected day is the supplier\'s lead time', () {
      final p = proposeOrder(entry: (recipient: '', expectedOn: null, expectedIsProposed: false), defaults: contact, lineLeads: const [], today: today);
      expect((p.email, p.contactName, p.expectedOn), ('ana@acme.test', 'Ana', DateTime(2026, 11, 9)));
    });

    test('the longest lead time of the articles comes before the supplier\'s', () {
      final p = proposeOrder(entry: (recipient: '', expectedOn: null, expectedIsProposed: false), defaults: contact, lineLeads: const [3, null, 8], today: today);
      expect(p.expectedOn, DateTime(2026, 11, 12));
    });

    test('a typed recipient and a typed day stay; a day still the one proposed follows', () {
      final typed = proposeOrder(
        entry: (recipient: 'me@x.test', expectedOn: DateTime(2026, 12, 2), expectedIsProposed: false),
        defaults: contact,
        lineLeads: const [3],
        today: today,
      );
      expect((typed.email, typed.contactName, typed.expectedOn), (null, null, null));
      final proposed = proposeOrder(
        entry: (recipient: 'me@x.test', expectedOn: DateTime(2026, 11, 9), expectedIsProposed: true),
        defaults: contact,
        lineLeads: const [3],
        today: today,
      );
      expect(proposed.expectedOn, DateTime(2026, 11, 7));
    });

    test('with nothing given nothing is proposed', () {
      final p = proposeOrder(entry: (recipient: '', expectedOn: null, expectedIsProposed: false), defaults: _none, lineLeads: const [], today: today);
      expect((p.email, p.expectedOn), (null, null));
    });
  });

  test('the currency of a proposal: the article\'s, then the supplier\'s, then the business\'s', () {
    expect(proposalCurrency(article: 'CHF', supplier: 'USD', business: 'EUR'), 'CHF');
    expect(proposalCurrency(supplier: 'USD', business: 'EUR'), 'USD');
    expect(proposalCurrency(business: 'EUR'), 'EUR');
  });
}
