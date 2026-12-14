// SPDX-License-Identifier: AGPL-3.0-or-later
// #3401 -- the data model stands alone: a set resolves a row by date and its
// revision changes with the rows. The detailed tests stay in the application.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:test/test.dart';

void main() {
  test('an empty set has a stable revision and no rows', () {
    const empty = TaxReferenceSet([]);
    expect(empty.rows, isEmpty);
    expect(empty.revision, const TaxReferenceSet([]).revision);
  });

  test('#3637 a deposit is invoiced only where a country row in force says so', () {
    Map<String, Object?> row(String country, {bool supported = true, String? validTo}) => {
          'domain': 'issuing_gate', 'country': country, 'key': 'appointment_deposit', 'valid_from': '1900-01-01',
          'valid_to': validTo,
          'value': {'supported': supported, 'requires_tax_number': false, 'national_channel_required': false},
          'source': 'test', 'confirmed': true,
        };
    final set = TaxReferenceSet.parse([row('FR'), row('ES', supported: false), row('IT', validTo: '2000-01-01')]);
    expect(set.depositInvoiceSupported('fr'), isTrue);
    expect(set.depositInvoiceSupported('DE'), isFalse, reason: 'no row: no deposit');
    expect(set.depositInvoiceSupported('ES'), isFalse, reason: 'a row that says no');
    expect(set.depositInvoiceSupported('IT', asOf: '2026-12-14'), isFalse, reason: 'a version no longer in force');
  });
}
