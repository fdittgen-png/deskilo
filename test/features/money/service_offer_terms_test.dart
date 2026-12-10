// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 2 -- the terms a public price is compared by travel to and from a row of public.services unchanged; a
// term not stated is null on the row, and a unit this version does not know reads as not stated.
import 'package:deskilo/features/money/domain/service_offer_terms.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const all = ServiceOfferTerms(
    unit: ServiceOfferUnit.session,
    resource: 'meeting_room',
    partySize: 8,
    eligibility: 'members',
    feesCents: 500,
  );

  test('every term round-trips through a row', () {
    expect(ServiceOfferTerms.fromRow(all.toRow()), all);
    expect(all.complete, isTrue);
  });

  test('nothing stated is nulls on the row, and incomplete', () {
    expect(ServiceOfferTerms.none.toRow().values, everyElement(isNull));
    expect(ServiceOfferTerms.fromRow(const {}), ServiceOfferTerms.none);
    expect(
      const ServiceOfferTerms(unit: ServiceOfferUnit.day).complete,
      isFalse,
    );
  });

  test('a unit this version does not know reads as not stated', () {
    expect(
      ServiceOfferTerms.fromRow(const {'offer_unit': 'week'}).unit,
      isNull,
    );
  });
}
