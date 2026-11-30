// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- who files the VAT returns of a business in one country, with the day the facts apply from (1038). A change is a new row with
// a later day; a row is never changed, only retired. Each return records the profile in force on its last day when it is prepared.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

export 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart' show VatFilerProfile;

/// The wire keys of a country's own facts.
abstract final class VatFilingFactKeys {
  static const declarantFiscalCode = 'declarant_fiscal_code';
  static const declarantRole = 'declarant_role';
  static const monthlyRefund = 'monthly_refund';
  static const immediateSupply = 'immediate_supply';
  static const cashCriterionRecipient = 'cash_criterion_recipient';
}

/// One kept row: a country, the facts and whether it is retired.
class VatFilingProfile {
  const VatFilingProfile({required this.id, required this.countryCode, required this.facts, this.retired = false});

  final String id;
  final String countryCode;
  final VatFilerProfile facts;
  final bool retired;

  factory VatFilingProfile.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'vat_filing_profiles');
    return VatFilingProfile(
      id: r.string('id'),
      countryCode: r.string('country_code'),
      facts: VatFilerProfile.fromJson(json),
      retired: r.boolOr('retired', fallback: false) || r.stringOrNull('retired_at') != null,
    );
  }
}

/// The profile of [countryCode] in force on [day] among [profiles]: the latest active one that applies from that day or before.
VatFilingProfile? vatFilingProfileAt(List<VatFilingProfile> profiles, String countryCode, DateTime day) {
  VatFilingProfile? best;
  for (final p in profiles) {
    if (p.retired || p.countryCode != countryCode || p.facts.validFrom.isAfter(day)) continue;
    if (best == null || p.facts.validFrom.isAfter(best.facts.validFrom)) best = p;
  }
  return best;
}

/// Reads and keeps the VAT filing profiles of a business.
abstract interface class VatFilingProfileRepository {
  /// Every row, active and retired.
  Future<List<VatFilingProfile>> profiles(String workspaceId);

  /// A new row for [countryCode] from [facts]' day; a row of the same country and day is retired by it.
  Future<VatFilingProfile> save(String workspaceId, {required String countryCode, required VatFilerProfile facts, required String requestId});

  /// Retires [id], or brings it back.
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId});
}

/// The body the save command takes.
Map<String, Object?> vatFilingProfileWire(String countryCode, VatFilerProfile f) => {
  'country_code': countryCode,
  'valid_from': f.validFrom.toIso8601String().substring(0, 10),
  'tax_office': f.taxOffice,
  'tax_office_code': f.taxOfficeCode,
  'tax_number': f.taxNumber,
  'period': f.period,
  'facts': f.facts,
};
