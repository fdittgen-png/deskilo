// SPDX-License-Identifier: AGPL-3.0-or-later
// #4518, #4521 -- what a purchase order starts from, resolved in one pure place: a typed value, then the article's, then the supplier's,
// then nothing; only an empty entry (or the price and the day still proposed) is filled; a price in another currency than the order's is
// shown, never applied; the currency is the article's, else the supplier's, else the business's.
import 'package:deskilo/features/money/domain/purchase_order_proposals.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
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

const _standard = VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true);
const _reduced = VatRate(id: 'r-55', label: 'Reduced', percent: 5.5);
const _books = VatRate(id: 'r-books', label: 'Books', percent: 5.5);

void main() {
  group('the VAT of a line', () {
    double? rate(String supplier, {String? item, String? group, double? billed, List<VatRate> rates = const [_standard, _reduced]}) => proposeVatRate(
      rates: rates,
      place: SupplierPlace.of(supplier: supplier, business: 'FR'),
      groupRateId: group,
      itemRateId: item,
      lastBillPercent: billed,
    )?.percent;

    test('beer is 20 %, coffee 5.5 %, and a supplier abroad gets nothing', () {
      expect(rate('FR', item: 'r-20'), 20);
      expect(rate('fr', item: 'r-55'), 5.5);
      expect(rate('BE', item: 'r-20', group: 'r-55', billed: 20), isNull);
    });

    test('the purchase rate of the group comes first, an item without a rate of its own is under the default', () {
      expect(rate('FR', item: 'r-20', group: 'r-55'), 5.5);
      expect(rate('FR', item: ''), 20);
    });

    test('a supplier without a country gets the rate of the group or of its last bill, never the item\'s own', () {
      expect(rate('', item: 'r-20'), isNull);
      expect(rate('', item: 'r-20', group: 'r-20'), 20);
      expect(rate('', item: 'r-20', billed: 5.5), 5.5);
    });

    test('a billed percent that two rates share, or that no active rate has, proposes nothing', () {
      expect(rate('', billed: 5.5, rates: const [_reduced, _books]), isNull);
      expect(rate('', billed: 19), isNull);
      expect(rate('', billed: 20, rates: const [VatRate(id: 'r-20', label: 'Old', percent: 20, active: false)]), isNull);
    });
  });

  group('what is new against the article', () {
    bool differs(SupplierItemTerms? terms, {int price = 450, String unit = 'box', String currency = 'EUR'}) =>
        differsFromArticle(terms: terms, articleUnit: terms?.purchaseUnit, priceCents: price, unit: unit, orderCurrency: currency);

    test('no article, another price or another unit is new; the same is not', () {
      expect(differs(null), isTrue);
      expect(differs(_terms, price: 460), isTrue);
      expect(differs(_terms, unit: 'piece'), isTrue);
      expect(differs(_terms), isFalse);
    });

    test('an article priced in another currency is left alone', () {
      expect(differs(_terms, price: 1, currency: 'CHF'), isFalse);
    });
  });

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
}
