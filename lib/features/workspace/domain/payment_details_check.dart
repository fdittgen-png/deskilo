// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4647 -- the bank details members are told to pay into, checked before they are saved: an IBAN by its shape and
// its check digits (its country's exact length is the server's), a BIC by its shape, a Swiss QR-IBAN by its institution range, a
// bank code by the country's scheme, a PayPal handle without spaces. Pure: the form shows each problem under
// its field, and the server holds the same rules.
import '../../../core/codes/dk_code.dart';
import '../../../core/country/country_catalog.dart';
import 'payment_instructions.dart';

export 'payment_instructions.dart' show PaymentInstructions;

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


final _ibanForm = RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$');
final _bicForm = RegExp(r'^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}([A-Z0-9]{3})?$');

String _compact(String raw) => raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

/// The problem of [raw] as an IBAN, or null when it is one (or empty).
PaymentDetailProblem? _ibanProblem(String raw) {
  final iban = _compact(raw);
  if (iban.isEmpty) return null;
  // The exact length of each country's IBAN is the server's to say (DKP03): the shape and the check digits catch a
  // typo here.
  if (!_ibanForm.hasMatch(iban)) {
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
PaymentDetailProblem? _qrIbanProblem(String raw) {
  final problem = _ibanProblem(raw);
  if (problem != null) return problem;
  final iban = _compact(raw);
  if (iban.isEmpty) return null;
  // The QR-IBAN's country is the server's to say (DKP06): its institution range is checked here.
  final institution = int.parse(iban.substring(4, 9).replaceAll(RegExp('[^0-9]'), '0'));
  return institution >= 30000 && institution <= 31999 ? null : PaymentDetailProblem.qrIbanRange;
}

/// The problem of [raw] as a BIC, or null when it is one (or empty).
PaymentDetailProblem? _bicProblem(String raw) {
  final bic = _compact(raw);
  return bic.isEmpty || _bicForm.hasMatch(bic) ? null : PaymentDetailProblem.bicShape;
}

/// The problem of [raw] as the bank code of [scheme], or null when it is one (or empty). An IBAN country's
/// bank code is part of its IBAN, so it is not checked on its own; #5115: nor is one of a country the app does not
/// know (null), whose shape the server holds.
PaymentDetailProblem? _bankCodeProblem(String raw, BankingScheme? scheme) {
  final code = _compact(raw);
  if (code.isEmpty) return null;
  final ok = switch (scheme) {
    BankingScheme.uk => RegExp(r'^[0-9]{6}$').hasMatch(code),
    BankingScheme.us => RegExp(r'^[0-9]{9}$').hasMatch(code) && _abaChecksum(code),
    BankingScheme.ca => RegExp(r'^[0-9]{8}$').hasMatch(code),
    BankingScheme.sepa || BankingScheme.ch || null => true,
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
/// #5115 -- a null [scheme] (a country the app does not know) checks only what holds everywhere.
Map<String, PaymentDetailProblem> paymentDetailProblems(PaymentInstructions instructions, BankingScheme? scheme) => {
      'iban': ?_ibanProblem(instructions.iban),
      if (scheme == BankingScheme.ch) 'qrIban': ?_qrIbanProblem(instructions.qrIban),
      'bic': ?_bicProblem(instructions.bic),
      'bankCode': ?_bankCodeProblem(instructions.bankCode, scheme),
      if (instructions.paypalMe.trim().contains(RegExp(r'\s'))) 'paypalMe': PaymentDetailProblem.paypalSpace,
    };

/// #4647 -- the field (as [paymentDetailProblems] names it) and the problem of a refusal the server gave by [code] for
/// its field [serverField] (`iban`, `qr_iban`, `bic`, `bank_code`, `paypal_me`), or null for any other refusal.
({String field, PaymentDetailProblem problem})? paymentDetailRefusal(String? code, String? serverField) {
  final problem = switch (code) {
    DkCode.dkp03 => PaymentDetailProblem.ibanShape,
    DkCode.dkp04 => PaymentDetailProblem.ibanCheckDigits,
    DkCode.dkp05 => PaymentDetailProblem.bicShape,
    DkCode.dkp06 => PaymentDetailProblem.qrIbanRange,
    DkCode.dkp07 => PaymentDetailProblem.bankCodeShape,
    DkCode.dkp08 => PaymentDetailProblem.paypalSpace,
    _ => null,
  };
  final field = switch (serverField) {
    'iban' => 'iban',
    'qr_iban' => 'qrIban',
    'bic' => 'bic',
    'bank_code' => 'bankCode',
    'paypal_me' => 'paypalMe',
    _ => null,
  };
  return problem == null || field == null ? null : (field: field, problem: problem);
}
