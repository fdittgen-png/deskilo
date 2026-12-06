// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4647 -- the bank details members are told to pay into, checked before they are saved: an IBAN by its
// country's length and its check digits, a BIC by its shape, a Swiss QR-IBAN by its institution range, a
// bank code by the country's scheme, a PayPal handle without spaces. Pure: the form shows each problem under
// its field, and the server holds the same rules.
import '../../../core/country/country_catalog.dart';
import 'payment_instructions.dart';

/// What is wrong with one field.
enum PaymentDetailProblem {
  /// Not letters and digits of an IBAN's shape, or the wrong length for its country.
  ibanShape,

  /// The shape is right but the check digits do not match: a character is mistyped.
  ibanCheckDigits,

  /// Not 8 or 11 characters of a BIC's shape.
  bicShape,

  /// A valid IBAN that is not a QR-IBAN (institution identifier 30000 to 31999, Switzerland or Liechtenstein).
  qrIbanRange,

  /// Not the shape the country's banks route by (a sort code, a routing number, a transit number).
  bankCodeShape,

  /// A PayPal handle with a space in it.
  paypalSpace,
}


/// The length of an IBAN by its country (ISO 13616 registry), for the countries a business here banks in.
const _ibanLengths = {
  'AD': 24, 'AT': 20, 'BE': 16, 'BG': 22, 'CH': 21, 'CY': 28, 'CZ': 24, 'DE': 22, 'DK': 18, 'EE': 20,
  'ES': 24, 'FI': 18, 'FR': 27, 'GB': 22, 'GR': 27, 'HR': 21, 'HU': 28, 'IE': 22, 'IS': 26, 'IT': 27,
  'LI': 21, 'LT': 20, 'LU': 20, 'LV': 21, 'MC': 27, 'MT': 31, 'NL': 18, 'NO': 15, 'PL': 28, 'PT': 25,
  'RO': 24, 'SE': 24, 'SI': 19, 'SK': 24, 'SM': 27,
};

final _ibanForm = RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$');
final _bicForm = RegExp(r'^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?$');

String _compact(String raw) => raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

/// The problem of [raw] as an IBAN, or null when it is one (or empty).
PaymentDetailProblem? ibanProblem(String raw) {
  final iban = _compact(raw);
  if (iban.isEmpty) return null;
  final length = _ibanLengths[iban.length >= 2 ? iban.substring(0, 2) : ''];
  if (!_ibanForm.hasMatch(iban) || (length != null && iban.length != length)) {
    return PaymentDetailProblem.ibanShape;
  }
  return _mod97(iban.substring(4) + iban.substring(0, 4)) == 1 ? null : PaymentDetailProblem.ibanCheckDigits;
}

/// ISO 7064 MOD 97-10 over letters read as 10..35, digit by digit so no number grows past an int.
int _mod97(String s) {
  var rest = 0;
  for (final unit in s.codeUnits) {
    final value = unit <= 0x39 ? unit - 0x30 : unit - 0x41 + 10;
    rest = (value < 10 ? rest * 10 + value : rest * 100 + value) % 97;
  }
  return rest;
}

/// The problem of [raw] as a QR-IBAN, or null when it is one (or empty).
PaymentDetailProblem? qrIbanProblem(String raw) {
  final problem = ibanProblem(raw);
  if (problem != null) return problem;
  final iban = _compact(raw);
  if (iban.isEmpty) return null;
  final institution = int.parse(iban.substring(4, 9).replaceAll(RegExp('[^0-9]'), '0'));
  final swiss = iban.startsWith('CH') || iban.startsWith('LI');
  return swiss && institution >= 30000 && institution <= 31999 ? null : PaymentDetailProblem.qrIbanRange;
}

/// The problem of [raw] as a BIC, or null when it is one (or empty).
PaymentDetailProblem? bicProblem(String raw) {
  final bic = _compact(raw);
  return bic.isEmpty || _bicForm.hasMatch(bic) ? null : PaymentDetailProblem.bicShape;
}

/// The problem of [raw] as the bank code of [scheme], or null when it is one (or empty). An IBAN country's
/// bank code is part of its IBAN, so it is not checked on its own.
PaymentDetailProblem? bankCodeProblem(String raw, BankingScheme scheme) {
  final code = _compact(raw);
  if (code.isEmpty) return null;
  final ok = switch (scheme) {
    BankingScheme.uk => RegExp(r'^[0-9]{6}$').hasMatch(code),
    BankingScheme.us => RegExp(r'^[0-9]{9}$').hasMatch(code) && _abaChecksum(code),
    BankingScheme.ca => RegExp(r'^[0-9]{8}$').hasMatch(code),
    BankingScheme.sepa || BankingScheme.ch => true,
  };
  return ok ? null : PaymentDetailProblem.bankCodeShape;
}

/// An ABA routing number's check: 3, 7, 1 weights over its nine digits sum to a multiple of ten.
bool _abaChecksum(String digits) {
  const weights = [3, 7, 1, 3, 7, 1, 3, 7, 1];
  var sum = 0;
  for (var i = 0; i < 9; i++) {
    sum += weights[i] * (digits.codeUnitAt(i) - 0x30);
  }
  return sum % 10 == 0;
}

/// Every problem of [instructions] for a business banking by [scheme], by field name; empty when all is right.
Map<String, PaymentDetailProblem> paymentDetailProblems(PaymentInstructions instructions, BankingScheme scheme) => {
      'iban': ?ibanProblem(instructions.iban),
      if (scheme == BankingScheme.ch) 'qrIban': ?qrIbanProblem(instructions.qrIban),
      'bic': ?bicProblem(instructions.bic),
      'bankCode': ?bankCodeProblem(instructions.bankCode, scheme),
      if (instructions.paypalMe.trim().contains(RegExp(r'\s'))) 'paypalMe': PaymentDetailProblem.paypalSpace,
    };
