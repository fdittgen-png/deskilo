// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tax registration numbers the filing files check and print, written once for
// every country package (#3333); `lib/features/money/domain/vat_compliance.dart`
// re-exports them.

/// #2361 — the business number of a GST/HST registrant with its RT account:
/// `123456789 RT0001` (ETA s. 169(4); Input Tax Credit Information
/// Regulations). The server twin is the pattern in
/// `invoice_essentials_missing` (migration 0424).
bool isValidCanadianBn(String bn) => RegExp(
  r'^\d{9}RT\d{4}$',
).hasMatch(bn.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), ''));

/// #2361 — Revenu Québec's QST registration number: `1234567890 TQ0001`.
bool isValidQstNumber(String number) => RegExp(
  r'^\d{10}TQ\d{4}$',
).hasMatch(number.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), ''));

/// A Canadian registration number as it prints: `123456789 RT0001`,
/// `1234567890 TQ0001`. Anything else is returned as typed.
String formatCanadianRegistration(String number) {
  final id = number.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), '');
  final m = RegExp(r'^(\d{9}|\d{10})(RT|TQ)(\d{4})$').firstMatch(id);
  if (m == null) return number;
  return '${m[1]} ${m[2]}${m[3]}';
}

/// #2360 — the Swiss UID (Unternehmens-Identifikationsnummer) of a
/// VAT-registered seller: `CHE-123.456.789 MWST` (art. 26 Abs. 2 lit. a
/// MWSTG; `TVA` and `IVA` in French and Italian). The ninth digit checks
/// the first eight (modulus 11, weights 5 4 3 2 7 6 5 4). The server twin
/// is `swiss_uid_valid` (migration 0420).
bool isValidSwissUid(String uid, {bool requireSuffix = true}) {
  final id = uid.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), '');
  final m = RegExp(r'^CHE(\d{9})(MWST|TVA|IVA)?$').firstMatch(id);
  if (m == null || (requireSuffix && m.group(2) == null)) return false;
  final digits = m.group(1)!.codeUnits.map((c) => c - 48).toList();
  const weights = [5, 4, 3, 2, 7, 6, 5, 4];
  var sum = 0;
  for (var i = 0; i < 8; i++) {
    sum += digits[i] * weights[i];
  }
  final check = 11 - sum % 11;
  return check != 10 && (check == 11 ? 0 : check) == digits[8];
}

/// The UID as it prints: `CHE-123.456.789 MWST`. Anything that is not
/// shaped like a UID is returned as typed.
String formatSwissUid(String uid) {
  final id = uid.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), '');
  final m = RegExp(r'^CHE(\d{3})(\d{3})(\d{3})(MWST|TVA|IVA)?$').firstMatch(id);
  if (m == null) return uid;
  return 'CHE-${m[1]}.${m[2]}.${m[3]}${m[4] == null ? '' : ' ${m[4]}'}';
}

/// [number] as it is compared: in capitals, without the spaces, dots and hyphens people write between its digits.
String _bare(String number) => number.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), '');

/// Whether the last of [digits] is the check digit of the others (Luhn: every second digit from the right counts double,
/// and the whole is a multiple of ten).
bool _passesLuhn(String digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    final digit = digits.codeUnitAt(digits.length - 1 - i) - 48;
    final counted = i.isOdd ? digit * 2 : digit;
    sum += counted > 9 ? counted - 9 : counted;
  }
  return sum % 10 == 0;
}

/// The country the SIREN, the SIRET and the checks of the VAT key and the postal code below belong to.
const sirenCountry = 'FR';

/// The number of a French business: nine digits, the last one a check digit.
bool isValidSiren(String siren) {
  final id = _bare(siren);
  return RegExp(r'^\d{9}$').hasMatch(id) && _passesLuhn(id);
}

/// La Poste has more places than numbers with a check digit: theirs may also add up to a multiple of five.
const _laPosteSiren = '356000000';

/// The number of one place of a French business: its SIREN and five digits more, the last one a check digit. With
/// [siren], it must be a place of that business.
bool isValidSiret(String siret, {String siren = ''}) {
  final id = _bare(siret);
  if (!RegExp(r'^\d{14}$').hasMatch(id)) return false;
  final business = _bare(siren);
  if (business.isNotEmpty && !id.startsWith(business)) return false;
  if (_passesLuhn(id)) return true;
  return id.startsWith(_laPosteSiren) && id.codeUnits.fold(0, (sum, c) => sum + c - 48) % 5 == 0;
}

/// The SIREN that [legalId] names, a SIREN or a SIRET; empty where it is neither by its length.
String _sirenOf(String legalId) {
  final id = _bare(legalId);
  return RegExp(r'^\d{9}(\d{5})?$').hasMatch(id) ? id.substring(0, 9) : '';
}

/// What a French VAT number tells about itself.
enum FrenchVatFit {
  /// Its key fits the SIREN in it.
  fits,

  /// Its key holds letters: such keys exist, and how they are made is not published.
  keyUnknown,

  /// It is not FR, two characters and nine digits.
  form,

  /// Its key or the check digit of the SIREN in it does not fit.
  digits,

  /// It is the number of another business than the SIREN beside it.
  otherSiren,
}

/// How the French VAT number [vatId] fits, and whether it belongs to the business of [legalId] (a SIREN or a SIRET;
/// anything else says nothing about it).
FrenchVatFit frenchVatFit(String vatId, {String legalId = ''}) {
  final m = RegExp(r'^FR([A-Z0-9]{2})(\d{9})$').firstMatch(_bare(vatId));
  if (m == null) return FrenchVatFit.form;
  final key = int.tryParse(m[1]!);
  final siren = m[2]!;
  // a number of Monaco starts with three zeros and holds no SIREN, so only its key can be told
  final impossible = !siren.startsWith('000') && !_passesLuhn(siren);
  if (impossible || (key != null && key != (12 + 3 * (int.parse(siren) % 97)) % 97)) return FrenchVatFit.digits;
  final business = _sirenOf(legalId);
  if (business.isNotEmpty && business != siren) return FrenchVatFit.otherSiren;
  return key == null ? FrenchVatFit.keyUnknown : FrenchVatFit.fits;
}

/// A French postal code: five digits.
bool isFrenchPostalCode(String code) => RegExp(r'^\d{5}$').hasMatch(_bare(code));
