// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the KSeF FA(3) profile identifies a party: the NIP of a Polish one, the
// VAT number of another EU business, what a foreign buyer has, or BrakID.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// How KSeF FA(3) identifies the buyer (Podmiot2).
sealed class KsefBuyerId {}

/// A Polish buyer, by its NIP.
class KsefNip extends KsefBuyerId {
  KsefNip(this.nip);
  final String nip;
}

/// Another EU business, by its VAT number.
class KsefEuVat extends KsefBuyerId {
  KsefEuVat(this.country, this.number);
  final String country;
  final String number;
}

/// A buyer outside the Union, by what identifies it.
class KsefForeign extends KsefBuyerId {
  KsefForeign(this.country, this.number);
  final String country;
  final String number;
}

/// No identifier: BrakID.
class KsefNoId extends KsefBuyerId {}

/// Northern Ireland's VAT prefix: not a member state, but KSeF files its
/// buyers' VAT numbers as an EU number, as the Union does for goods.
const _northernIreland = 'XI';

/// Whether KSeF files [code] as an EU VAT prefix: a member state of the
/// reference data in the context, an alias row of it resolved (Greece's `EL`
/// included), or Northern Ireland.
bool _isEuPrefix(String code, InvoiceDocumentContext c) =>
    code == _northernIreland ||
    c.euMemberStates.contains(c.euCodeAliases[code] ?? code);

/// A Polish buyer is identified by its NIP, another EU business by its
/// VAT number, anyone else by what they have — or BrakID.
KsefBuyerId ksefBuyerId(DocumentParty buyer, InvoiceDocumentContext c) {
  final country = buyer.country.toUpperCase();
  final vat = buyer.vatId.replaceAll(RegExp(r'[\s.\-]'), '').toUpperCase();
  if (country == 'PL') {
    final nip = ksefNip(vat.isNotEmpty ? vat : buyer.legalId);
    return RegExp(r'^[1-9]((\d[1-9])|([1-9]\d))\d{7}$').hasMatch(nip)
        ? KsefNip(nip)
        : KsefNoId();
  }
  if (vat.isNotEmpty) {
    final match = RegExp(r'^([A-Z]{2})([0-9A-Z+*]{1,12})$').firstMatch(vat);
    final code = match?.group(1) == 'GR' ? 'EL' : match?.group(1);
    if (match != null && code != null && _isEuPrefix(code, c)) {
      return KsefEuVat(code, match.group(2)!);
    }
    return KsefForeign(country, vat.length > 50 ? vat.substring(0, 50) : vat);
  }
  return KsefNoId();
}

/// 'PL 526-000-12-46' → '5260001246'.
String ksefNip(String id) {
  final digits = id.toUpperCase().replaceFirst(RegExp(r'^PL'), '');
  return digits.replaceAll(RegExp(r'\D'), '');
}
