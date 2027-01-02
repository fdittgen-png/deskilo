// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What can be told of the numbers of a business by looking at them: a mistyped digit, a VAT number of another form or of
// another business, a postal code that is too short. A doubt is said beside the field and never keeps anybody from
// saving, and a number nobody here knows the rule of has none.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show looksLikeEuVatId;
import 'package:deskilo_jurisdiction_standards/deskilo_jurisdiction_standards.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;


/// Why a number cannot be right.
enum PartyNumberDoubt {
  /// The digits do not fit their check digit.
  digits,

  /// Neither the nine digits of a SIREN nor the fourteen of a SIRET.
  sirenLength(unfinished: true),

  /// Not the form of the country the VAT number starts with.
  vatForm(unfinished: true),

  /// The VAT number of another business than the registration number beside it.
  otherSiren,

  /// Not a postal code of the country.
  postalCode(unfinished: true);

  const PartyNumberDoubt({this.unfinished = false});

  /// Whether the number may only be unfinished: it is said once the person has left the field.
  final bool unfinished;
}

/// Whether [country] is the one whose registration numbers and postal codes are known here.
bool _french(String country) => country.trim().toUpperCase() == sirenCountry;

/// What is wrong with the registration number [number] of a business in [country], if anything can be told. An
/// association's number holds letters and is not checked.
PartyNumberDoubt? registrationDoubt(String number, {required String country}) {
  final digits = number.replaceAll(RegExp(r'[\s.\-]'), '');
  if (!_french(country) || !RegExp(r'^\d+$').hasMatch(digits)) return null;
  return switch (digits.length) {
    9 => isValidSiren(digits) ? null : PartyNumberDoubt.digits,
    14 => isValidSiret(digits) ? null : PartyNumberDoubt.digits,
    _ => PartyNumberDoubt.sirenLength,
  };
}

/// What is wrong with the VAT number [number], by the country it starts with. With the [registration] number of a
/// business in [country], a French one is also told against it. [reference] holds the forms of the countries; null while
/// they are not read.
PartyNumberDoubt? vatNumberDoubt(
  String number, {
  required TaxReferenceSet? reference,
  String registration = '',
  String country = '',
}) {
  // a number without its country, or an installation whose forms are not read yet: nothing can be told
  if (!RegExp(r'^\s*[A-Za-z]{2}').hasMatch(number) || reference == null) return null;
  if (!looksLikeEuVatId(number, reference: reference)) return PartyNumberDoubt.vatForm;
  if (vatNumberCountry(number) != sirenCountry) return null;
  return switch (frenchVatFit(number, legalId: _french(country) ? registration : '')) {
    FrenchVatFit.digits => PartyNumberDoubt.digits,
    FrenchVatFit.otherSiren => PartyNumberDoubt.otherSiren,
    // the suffix of the scheme for small businesses is a form of its own, which the check above has passed
    FrenchVatFit.fits || FrenchVatFit.keyUnknown || FrenchVatFit.form => null,
  };
}

/// The country letters the VAT number [number] starts with.
String vatNumberCountry(String number) {
  final text = number.trim().toUpperCase();
  return text.length < 2 ? text : text.substring(0, 2);
}

/// What is wrong with the postal code [code] of an address in [country], if anything can be told.
PartyNumberDoubt? postalCodeDoubt(String code, {required String country}) =>
    !_french(country) || code.trim().isEmpty || isFrenchPostalCode(code) ? null : PartyNumberDoubt.postalCode;
