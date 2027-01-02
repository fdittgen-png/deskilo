// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- one essential an invoice still lacks, as the server names it
// (stable keys: 0365, 0434, 0792, 9999). Decoded once here; the words and the
// checks switch on it. A key's prefix still says whose fact it is
// (`seller_`, `buyer_`, `vat_`), so a key from a newer server that this app
// does not know is shown as its own text and still counted on the right side.
///
/// A line that was recorded with VAT by a business that charges none is named beside them ([lineChargedVat]).
enum InvoiceMissing {
  invoiceFeatureDisabled('invoice_feature_disabled'),
  sellerAddress('seller_address'),
  sellerVatId('seller_vat_id'),

  // 1290 -- nobody said yet how the business stands towards VAT, and this would be its first invoice
  sellerRegimeUnconfirmed('seller_regime_unconfirmed'),
  exemptionReason('exemption_reason'),
  buyerName('buyer_name'),
  buyerAddress('buyer_address'),
  buyerVatId('buyer_vat_id'),
  sellerCountryUnsupported('seller_country_unsupported'),
  sellerTaxNumber('seller_tax_number'),
  buyerTaxId('buyer_tax_id'),
  vatNationalCurrency('vat_national_currency'),
  sellerVatIdFormat('seller_vat_id_format'),
  sellerUidFormat('seller_uid_format'),
  sellerBnFormat('seller_bn_format'),
  sellerQstNumber('seller_qst_number'),
  correctionReason('correction_reason'),
  vatRateUnresolved('vat_rate_unresolved'),
  vatLineZeroUnexplained('vat_line_zero_unexplained'),
  vatChargedNotRegistered('vat_charged_not_registered'),
  vatTreatmentUnreviewed('vat_treatment_unreviewed'),
  viesUnverified('vies_unverified'),
  buyerCapacityUnknown('buyer_capacity_unknown'),
  salesTaxRateUnset('sales_tax_rate_unset'),
  salesTaxTaxabilityUnset('sales_tax_taxability_unset'),
  territoryOutsideVat('territory_outside_vat'),
  sellerRegion('seller_region'),
  buyerRegion('buyer_region'),

  // #5113 (1212) -- the member's site is in another country with another currency: a house, not a site
  sellerSiteNeedsHouse('seller_site_needs_house'),

  // #5113 (1212) -- the site or the business changed while the invoice was made
  sellerSiteChanged('seller_site_changed'),

  /// A key a newer server sent and this app does not know (#3730): shown
  /// as its own text.
  unknown('');

  const InvoiceMissing(this.wire);

  /// The key the server sends.
  final String wire;

  /// [raw] as this app reads it; a key it does not know is [unknown].
  static InvoiceMissing fromWire(String? raw) {
    for (final m in values) {
      if (m != unknown && m.wire == raw) return m;
    }
    return unknown;
  }
}

final _chargedLine = RegExp(r'^line_(\d+)_vat_charged:(\d+(?:\.\d+)?)$');

/// [key] read as a line of the invoice that was recorded with VAT (`line_2_vat_charged:5.5`): its place and its rate in
/// percent; null for any other key.
({String position, num percent})? lineChargedVat(String key) {
  final m = _chargedLine.firstMatch(key);
  return m == null ? null : (position: m.group(1)!, percent: num.parse(m.group(2)!));
}
