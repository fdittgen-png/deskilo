// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 (decision of 11 November 2026, point 2) -- prices stand side by side only under one key. The review's oracle:
// different resource, covered time, party size, eligibility or fees make otherwise identical EUR/day/gross offers
// non-comparable; identical terms with different amounts rank; an unknown term or a stale quote never wins the cheapest
// badge; a change of label changes nothing; no currency is converted.
import 'package:deskilo/features/directory/domain/offer_comparison.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 10, 9);

Offer _offer(
  String source, {
  int price = 2400,
  String currency = 'EUR',
  OfferUnit? unit = OfferUnit.day,
  int? minutes,
  String? resource = 'desk',
  int? party = 1,
  String? eligibility = 'anyone',
  int? fees = 0,
  OfferCertainty certainty = OfferCertainty.quoted,
  DateTime? validUntil,
  PublicTaxTreatment tax = PublicTaxTreatment.included,
}) => Offer(
  source: source,
  terms: OfferTerms(
    currency: currency,
    priceMinor: price,
    taxTreatment: tax,
    certainty: certainty,
    unit: unit,
    coveredMinutes: minutes,
    resource: resource,
    partySize: party,
    eligibility: eligibility,
    mandatoryFeesMinor: fees,
    validUntil: validUntil ?? _now.add(const Duration(hours: 1)),
  ),
);

void main() {
  test(
    'identical terms rank by their total, and the cheapest quoted one is named',
    () {
      final c = compareOffers([
        _offer('b', price: 3000),
        _offer('a', price: 2500),
      ], _now);
      expect(c.groups, hasLength(1));
      expect(c.groups.single.offers.map((o) => o.source), ['a', 'b']);
      expect(c.groups.single.cheapest?.source, 'a');
      expect(c.apart, isEmpty);
    },
  );

  test('a mandatory fee counts in the total', () {
    final c = compareOffers([
      _offer('a', price: 2000, fees: 1000),
      _offer('b', price: 2500),
    ], _now);
    expect(c.groups.single.offers.map((o) => o.source), ['b', 'a']);
  });

  test('a hot desk and a private room, both EUR per day with tax, never stand together', () {
    final c = compareOffers([
      _offer('desk'),
      _offer('room', resource: 'office'),
    ], _now);
    expect(c.groups, hasLength(2));
  });

  for (final (name, other) in [
    ('the time it covers', _offer('x', unit: OfferUnit.session, minutes: 240)),
    ('for how many', _offer('x', party: 4)),
    ('who may take it', _offer('x', eligibility: 'members')),
    ('tax', _offer('x', tax: PublicTaxTreatment.excluded)),
    ('the currency (never converted)', _offer('x', currency: 'CHF')),
  ]) {
    test('a different $name makes another group', () {
      expect(compareOffers([_offer('a'), other], _now).groups, hasLength(2));
    });
  }

  test('sessions of different lengths are different offers; of the same length, one group', () {
    final four = _offer('a', unit: OfferUnit.session, minutes: 240);
    final eight = _offer('b', unit: OfferUnit.session, minutes: 480);
    expect(compareOffers([four, eight], _now).groups, hasLength(2));
    expect(
      compareOffers([
        four,
        _offer('c', unit: OfferUnit.session, minutes: 240),
      ], _now).groups,
      hasLength(1),
    );
  });

  test(
    'an unstated dimension stands apart with its reason, never in a group',
    () {
      final c = compareOffers([
        _offer('unit', unit: null),
        _offer('time', unit: OfferUnit.session),
        _offer('resource', resource: null),
        _offer('party', party: null),
        _offer('who', eligibility: ''),
        _offer('fees', fees: null),
      ], _now);
      expect(c.groups, isEmpty);
      expect(
        {for (final (o, r) in c.apart) o.source: r},
        {
          'unit': NotComparableReason.unit,
          'time': NotComparableReason.coveredTime,
          'resource': NotComparableReason.resource,
          'party': NotComparableReason.partySize,
          'who': NotComparableReason.eligibility,
          'fees': NotComparableReason.fees,
        },
      );
    },
  );

  test('an expired quote stands apart, even when it would be the cheapest', () {
    final c = compareOffers([
      _offer('old', price: 100, validUntil: _now),
      _offer('new'),
    ], _now);
    expect(c.apart.single.$2, NotComparableReason.expired);
    expect(c.groups.single.cheapest?.source, 'new');
  });

  test('an indicative rate is ranked but never named cheapest, nor lets a dearer quote be', () {
    final c = compareOffers([
      _offer('rate', price: 2000, certainty: OfferCertainty.indicative),
      _offer('quote', price: 2500),
    ], _now);
    expect(c.groups.single.offers.first.source, 'rate');
    expect(c.groups.single.cheapest, isNull);
  });

  test('a tie at the top names no cheapest', () {
    expect(
      compareOffers([_offer('a'), _offer('b')], _now).groups.single.cheapest,
      isNull,
    );
  });

  test('a label is no term: renaming an offer changes nothing', () {
    final before = compareOffers([
      _offer('a', price: 2500),
      _offer('b', price: 3000),
    ], _now);
    final after = compareOffers([
      _offer('A renamed', price: 2500),
      _offer('b', price: 3000),
    ], _now);
    expect(
      after.groups.single.cheapest?.terms.priceMinor,
      before.groups.single.cheapest?.terms.priceMinor,
    );
    expect(after.groups.length, before.groups.length);
  });

  test("a service that states only its price and minutes compares with nothing: the first term it leaves out is the reason", () {
    const service = PublicService(
      name: 'Day pass',
      priceMinor: 2500,
      currency: 'EUR',
      taxTreatment: PublicTaxTreatment.included,
      durationMinutes: 480,
    );
    final c = compareOffers([
      Offer(source: 's', terms: OfferTerms.ofService(service)),
    ], _now);
    expect(c.groups, isEmpty);
    expect(c.apart.single.$2, NotComparableReason.unit);
  });

  test('two services that state every term compare, both indicative: ranked, none named cheapest', () {
    PublicService day(int price) => PublicService(
      name: 'Day pass',
      priceMinor: price,
      currency: 'EUR',
      taxTreatment: PublicTaxTreatment.included,
      unit: 'day',
      resource: 'desk',
      partySize: 1,
      eligibility: 'anyone',
      feesMinor: 0,
    );
    final c = compareOffers([
      Offer(source: 'b', terms: OfferTerms.ofService(day(3000))),
      Offer(source: 'a', terms: OfferTerms.ofService(day(2500))),
    ], _now);
    expect(c.groups.single.offers.map((o) => o.source), ['a', 'b']);
    expect(c.groups.single.cheapest, isNull);
  });
}
