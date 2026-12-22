// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A region belongs to its country: it stays while the country is typed again
// and settles to the same one, and another country never gets it.
import 'package:deskilo/core/jurisdiction/address_region_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the region comes back with its own country and goes with no other', () {
    final address = AddressRegionDraft(country: 'IT', region: 'CA');
    address.settle('US');
    expect(address.region, '', reason: 'CA is California there, and was Cagliari');
    address.choose('ny');
    expect(address.region, 'NY');
    address.settle('Ital');
    expect(address.region, '');
    address.settle('it');
    expect((address.country, address.region), ('IT', 'CA'));
    expect(address.regionOf('US'), 'NY');
  });

  test('a stored region of a country that uses none stays with that country only', () {
    final address = AddressRegionDraft(country: 'FR', region: 'IDF');
    expect(address.region, 'IDF');
    address.settle('DE');
    expect(address.region, '');
    address.settle('FR');
    expect(address.region, 'IDF');
  });

  test('a region read without a country goes to the first country that has it', () {
    final address = AddressRegionDraft(region: 'MI');
    expect(address.regionOf('FR'), '');
    address.settle('IT');
    expect(address.region, 'MI');
    address.choose('');
    expect(address.region, '', reason: 'taken away by the person');
  });

  test('a refusal is about the country and the region it was said of', () {
    final address = AddressRegionDraft(country: 'IT')..problem = 'missing';
    address.settle('IT');
    expect(address.problem, 'missing');
    address.settle('FR');
    expect(address.problem, isNull);
    address
      ..problem = 'missing'
      ..choose('X');
    expect(address.problem, isNull);
  });
}
