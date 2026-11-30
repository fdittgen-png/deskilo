// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- who files a VAT return, as the return recorded it when it was prepared (`vat_declarations.filer`, 1038): the business as it
// stood (name, address, identifiers, the tax-point choice) and which filing profile row was in force on the period's last day. A profile
// row never changes (it is only retired), so naming it is as frozen as a copy, and its facts stay readable only under the profiles' own
// right. A filed return keeps its filer unchanged; a return prepared before 1038 recorded none.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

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

  factory VatFilerProfile.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'vat_filing_profiles');
    return VatFilerProfile(
      validFrom: r.dateTime('valid_from'),
      taxOffice: r.stringOr('tax_office'),
      taxOfficeCode: r.stringOr('tax_office_code'),
      taxNumber: r.stringOr('tax_number'),
      period: r.stringOr('period'),
      facts: r.objectOrEmpty('facts'),
    );
  }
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
  static VatReturnFiler? fromJson(Object? json) {
    if (json is! Map || !json.containsKey('recorded_at')) return null;
    final r = JsonReader.of(json, context: 'vat_declarations.filer');
    final profile = r.objectOrEmpty('profile');
    final p = JsonReader.of(profile, context: 'vat_declarations.filer.profile');
    return VatReturnFiler(
      recordedAt: r.dateTime('recorded_at').toUtc(),
      countryCode: r.stringOr('country_code'),
      name: r.stringOr('name'),
      street: r.stringOr('street'),
      postalCode: r.stringOr('postal_code'),
      city: r.stringOr('city'),
      vatId: r.stringOr('vat_id'),
      legalId: r.stringOr('legal_id'),
      vatTaxPoint: r.stringOr('vat_tax_point'),
      profileId: p.stringOrNull('id'),
      profileValidFrom: p.dateTimeOrNull('valid_from'),
    );
  }
}
