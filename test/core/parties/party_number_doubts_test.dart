// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a form says about a number that cannot exist, and about which numbers it says nothing because it does not know them.
import 'package:deskilo/core/parties/party_number_doubts.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a registration number is checked in France only, and only where it is made of digits', () {
    expect(registrationDoubt('123 456 782', country: 'FR'), isNull);
    expect(registrationDoubt('123 456 782 00010', country: 'fr'), isNull);
    expect(registrationDoubt('123456789', country: 'FR'), PartyNumberDoubt.digits);
    expect(registrationDoubt('12345678200011', country: 'FR'), PartyNumberDoubt.digits);
    expect(registrationDoubt('1234567', country: 'FR'), PartyNumberDoubt.sirenLength);
    expect(registrationDoubt('', country: 'FR'), isNull);
    // an association's number in the national register, and a number of a country whose rule is not known here
    expect(registrationDoubt('W123456789', country: 'FR'), isNull);
    expect(registrationDoubt('HRB 12', country: 'DE'), isNull);
    expect(registrationDoubt('123456789', country: ''), isNull);
  });

  test('a VAT number has the form of the country it starts with', () {
    expect(vatNumberDoubt('DE123456788', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('de 123 456 788', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('DE12345', reference: ActiveTaxReference.current), PartyNumberDoubt.vatForm);
    expect(vatNumberDoubt('EL123456789', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('EL12345678', reference: ActiveTaxReference.current), PartyNumberDoubt.vatForm);
    expect(vatNumberDoubt('XI123456789', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('ATU12345678', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('AT12345678', reference: ActiveTaxReference.current), PartyNumberDoubt.vatForm);
    expect(vatNumberDoubt('NL123456789B01', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('FR1112345678', reference: ActiveTaxReference.current), PartyNumberDoubt.vatForm);
    // a number without a country, and a country without a known form
    expect(vatNumberDoubt('', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('123456789', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('NO12', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('ZZ12', reference: ActiveTaxReference.current), isNull);
  });

  test('a French VAT number has its key, and the SIREN of the business', () {
    expect(vatNumberDoubt('FR11123456782', reference: ActiveTaxReference.current, registration: '123456782', country: 'FR'), isNull);
    expect(vatNumberDoubt('FR12123456782', reference: ActiveTaxReference.current), PartyNumberDoubt.digits);
    expect(vatNumberDoubt('FRAB123456782', reference: ActiveTaxReference.current), isNull);
    expect(vatNumberDoubt('FR11123456782', reference: ActiveTaxReference.current, registration: '987654324', country: 'FR'), PartyNumberDoubt.otherSiren);
    // a business elsewhere with a French VAT number has another registration number there
    expect(vatNumberDoubt('FR11123456782', reference: ActiveTaxReference.current, registration: '987654324', country: 'BE'), isNull);
  });

  test('a postal code is checked in France only', () {
    expect(postalCodeDoubt('34120', country: 'FR'), isNull);
    expect(postalCodeDoubt('3412', country: 'FR'), PartyNumberDoubt.postalCode);
    expect(postalCodeDoubt('', country: 'FR'), isNull);
    expect(postalCodeDoubt('1000', country: 'BE'), isNull);
  });
}
