// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The numbers a French business is entered under. Every number here is made up; its check digits were worked out by hand:
// 123456782 doubles to 2+7+7+3+5+8+3+4+1 = 40 and 987654324 to 4+4+3+8+5+3+7+7+9 = 50, both a multiple of ten; their VAT
// keys are (12 + 3 * 32) mod 97 = 11 and (12 + 3 * 33) mod 97 = 14.
import 'package:deskilo_jurisdiction_standards/deskilo_jurisdiction_standards.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a SIREN has nine digits and its check digit', () {
    expect(isValidSiren('123456782'), isTrue);
    expect(isValidSiren('123 456 782'), isTrue);
    expect(isValidSiren('123.456.782'), isTrue);
    expect(isValidSiren('123456789'), isFalse);
    expect(isValidSiren('12345678'), isFalse);
    expect(isValidSiren('1234567820'), isFalse);
    expect(isValidSiren(''), isFalse);
  });

  test('a SIRET has fourteen digits, its check digit, and the SIREN of its business in front', () {
    expect(isValidSiret('123 456 782 00010'), isTrue);
    expect(isValidSiret('12345678200011'), isFalse);
    expect(isValidSiret('123456782'), isFalse);
    expect(isValidSiret('12345678200010', siren: '123 456 782'), isTrue);
    expect(isValidSiret('12345678200010', siren: '987654324'), isFalse);
  });

  test('the places of La Poste pass by the sum of their digits or by the check digit', () {
    // the digits add up to 15, the check digit of the whole does not fit
    expect(isValidSiret('356 000 000 10000'), isTrue);
    // the check digit fits (20), the digits add up to 17
    expect(isValidSiret('35600000000030'), isTrue);
    expect(isValidSiret('35600000000002'), isFalse);
    // the sum helps nobody else: 1+2+...+8+2 = 38, and 2 more make 40, while the check digit would need 38 + 4 = 42
    expect(isValidSiret('12345678200020'), isFalse);
  });

  test('a French VAT number is FR, a key and the SIREN', () {
    expect(frenchVatFit('FR11123456782'), FrenchVatFit.fits);
    expect(frenchVatFit('fr 11 123 456 782'), FrenchVatFit.fits);
    expect(frenchVatFit('FR14 987 654 324'), FrenchVatFit.fits);
    expect(frenchVatFit('FR12123456782'), FrenchVatFit.digits);
    // the key of a SIREN that cannot exist: (12 + 3 * (123456789 mod 97)) mod 97 = (12 + 3 * 39) mod 97 = 32
    expect(frenchVatFit('FR32123456789'), FrenchVatFit.digits);
    expect(frenchVatFit('FR1112345678'), FrenchVatFit.form);
    expect(frenchVatFit('123456782'), FrenchVatFit.form);
  });

  test('a key with letters is right but unknown to us; a number of Monaco holds no SIREN', () {
    expect(frenchVatFit('FRAB123456782'), FrenchVatFit.keyUnknown);
    // (12 + 3 * (12345 mod 97)) mod 97 = (12 + 3 * 26) mod 97 = 90
    expect(frenchVatFit('FR90000012345'), FrenchVatFit.fits);
    expect(frenchVatFit('FR91000012345'), FrenchVatFit.digits);
  });

  test('the VAT number is told against the SIREN or the SIRET that is given', () {
    expect(frenchVatFit('FR11123456782', legalId: '123 456 782'), FrenchVatFit.fits);
    expect(frenchVatFit('FR11123456782', legalId: '12345678200010'), FrenchVatFit.fits);
    expect(frenchVatFit('FR11123456782', legalId: '987654324'), FrenchVatFit.otherSiren);
    expect(frenchVatFit('FRAB123456782', legalId: '987654324'), FrenchVatFit.otherSiren);
    // a registration that is no SIREN says nothing about it
    expect(frenchVatFit('FR11123456782', legalId: 'W123456789'), FrenchVatFit.fits);
    expect(frenchVatFit('FR11123456782', legalId: '12345'), FrenchVatFit.fits);
  });

  test('a French postal code has five digits', () {
    expect(isFrenchPostalCode('34120'), isTrue);
    expect(isFrenchPostalCode(' 01 000 '), isTrue);
    expect(isFrenchPostalCode('3412'), isFalse);
    expect(isFrenchPostalCode('341200'), isFalse);
    expect(isFrenchPostalCode('3412A'), isFalse);
  });
}
