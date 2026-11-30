// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- who files a VAT return, as the return recorded it when it was prepared (`vat_declarations.filer`, 1038): the business as it
// stood (name, address, identifiers, the tax-point choice) and which filing profile row was in force on the period's last day. A profile
// row never changes (it is only retired), so naming it is as frozen as a copy, and its facts stay readable only under the profiles' own
// right. A filed return keeps its filer unchanged; a return prepared before 1038 recorded none.

/// The dated facts of a filing profile: what a country's VAT file needs beyond the business's own identity.
class VatFilerProfile {
  const VatFilerProfile({
    required this.validFrom,
    this.taxOffice = '',
    this.taxOfficeCode = '',
    this.taxNumber = '',
    this.period = '',
    this.facts = const {},
  });

  /// The first day the facts apply.
  final DateTime validFrom;
  final String taxOffice;
  final String taxOfficeCode;

  /// The country's own tax number (the German Steuernummer); '' when the country files under the VAT identifier.
  final String taxNumber;

  /// 'month' | 'quarter' | 'annual'; '' when the business's own choice applies.
  final String period;

  /// The country's own facts, by their wire keys: the Italian declarant (`declarant_fiscal_code`, `declarant_role`) and the Spanish
  /// flags (`monthly_refund`, `immediate_supply`, `cash_criterion_recipient`).
  final Map<String, Object?> facts;

  String text(String key) => facts[key] is String ? facts[key]! as String : '';
  bool flag(String key) => facts[key] == true;

  factory VatFilerProfile.fromJson(Map<String, dynamic> json) => VatFilerProfile(
    validFrom: DateTime.parse(json['valid_from'] as String),
    taxOffice: json['tax_office'] as String? ?? '',
    taxOfficeCode: json['tax_office_code'] as String? ?? '',
    taxNumber: json['tax_number'] as String? ?? '',
    period: json['period'] as String? ?? '',
    facts: Map<String, Object?>.from(json['facts'] as Map? ?? const {}),
  );
}

/// What a return recorded of who files it.
class VatReturnFiler {
  const VatReturnFiler({
    required this.recordedAt,
    required this.countryCode,
    this.name = '',
    this.street = '',
    this.postalCode = '',
    this.city = '',
    this.vatId = '',
    this.legalId = '',
    this.vatTaxPoint = '',
    this.profileId,
    this.profileValidFrom,
  });

  final DateTime recordedAt;
  final String countryCode;
  final String name;
  final String street;
  final String postalCode;
  final String city;
  final String vatId;
  final String legalId;

  /// The business's tax-point choice as it stood (`invoice_legal.vat_tax_point`); '' for the country's default.
  final String vatTaxPoint;

  /// The profile row in force on the period's last day, and the day it applies from; null when the business kept none for its country.
  final String? profileId;
  final DateTime? profileValidFrom;

  /// The filer of [json] (`vat_declarations.filer`); null for the empty object a return prepared before 1038 holds.
  static VatReturnFiler? fromJson(Map<String, dynamic>? json) {
    if (json == null || json['recorded_at'] == null) return null;
    final profile = json['profile'] is Map ? Map<String, dynamic>.from(json['profile'] as Map) : null;
    return VatReturnFiler(
      recordedAt: DateTime.parse(json['recorded_at'] as String).toUtc(),
      countryCode: json['country_code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      street: json['street'] as String? ?? '',
      postalCode: json['postal_code'] as String? ?? '',
      city: json['city'] as String? ?? '',
      vatId: json['vat_id'] as String? ?? '',
      legalId: json['legal_id'] as String? ?? '',
      vatTaxPoint: json['vat_tax_point'] as String? ?? '',
      profileId: profile?['id'] as String?,
      profileValidFrom: profile == null ? null : DateTime.parse(profile['valid_from'] as String),
    );
  }
}
