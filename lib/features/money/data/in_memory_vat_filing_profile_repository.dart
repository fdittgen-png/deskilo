// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- the VAT filing profiles kept in memory (the Demo's, and the tests'), under the rules the server applies (1038): a row is never
// changed, only retired; saving again for the same country and day retires the row it replaces; each fact keeps its shape.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/vat_filing_profile.dart';

class InMemoryVatFilingProfiles implements VatFilingProfileRepository {
  InMemoryVatFilingProfiles();

  /// The Demo's business keeps its quarterly filing for its own country from the start of its first year of returns; none while its
  /// country is not known yet.
  InMemoryVatFilingProfiles.starter(String workspaceId, String countryCode) {
    if (countryCode.isEmpty) return;
    _byWorkspace[workspaceId] = [
      VatFilingProfile(
        id: '$workspaceId-vat-filer-${_next++}',
        countryCode: countryCode,
        facts: VatFilerProfile(validFrom: DateTime(2024), period: 'quarter'),
      ),
    ];
  }

  final Map<String, List<VatFilingProfile>> _byWorkspace = {};
  int _next = 0;

  List<VatFilingProfile> _of(String workspaceId) => _byWorkspace.putIfAbsent(workspaceId, () => []);

  PostgrestException _refused(String detail) =>
      PostgrestException(message: 'vat filing profile: $detail', code: DkCode.dkv03, details: detail);

  static const _flags = {VatFilingFactKeys.monthlyRefund, VatFilingFactKeys.immediateSupply, VatFilingFactKeys.cashCriterionRecipient};
  static const _texts = {VatFilingFactKeys.declarantFiscalCode, VatFilingFactKeys.declarantRole};

  void _check(String country, VatFilerProfile f) {
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(country) || f.taxOffice.length > 120 || f.taxOfficeCode.length > 60 || f.taxNumber.length > 40) {
      throw _refused('profile_malformed');
    }
    if (!const {'', 'month', 'quarter', 'annual'}.contains(f.period)) throw _refused('profile_malformed');
    for (final e in f.facts.entries) {
      final shaped = _flags.contains(e.key) ? e.value is bool : _texts.contains(e.key) && e.value is String;
      if (!shaped) throw _refused('facts_malformed');
    }
    if (!RegExp(r'^([A-Z0-9]{16}|[0-9]{11})?$').hasMatch(f.text(VatFilingFactKeys.declarantFiscalCode))) throw _refused('facts_malformed');
    if (!RegExp(r'^([0-9]{1,2})?$').hasMatch(f.text(VatFilingFactKeys.declarantRole))) throw _refused('facts_malformed');
  }

  @override
  Future<List<VatFilingProfile>> profiles(String workspaceId) async => [..._of(workspaceId)];

  @override
  Future<VatFilingProfile> save(String workspaceId, {required String countryCode, required VatFilerProfile facts, required String requestId}) async {
    _check(countryCode, facts);
    final all = _of(workspaceId);
    for (var i = 0; i < all.length; i++) {
      final p = all[i];
      if (!p.retired && p.countryCode == countryCode && p.facts.validFrom == facts.validFrom) {
        all[i] = VatFilingProfile(id: p.id, countryCode: p.countryCode, facts: p.facts, retired: true);
      }
    }
    final made = VatFilingProfile(id: '$workspaceId-vat-filer-${_next++}', countryCode: countryCode, facts: facts);
    all.add(made);
    return made;
  }

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    final all = _of(workspaceId);
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0) throw _refused('vat_filing_profile_unknown');
    final p = all[at];
    if (!retired && p.retired && all.any((x) => !x.retired && x.countryCode == p.countryCode && x.facts.validFrom == p.facts.validFrom)) {
      throw _refused('profile_taken');
    }
    all[at] = VatFilingProfile(id: p.id, countryCode: p.countryCode, facts: p.facts, retired: retired);
  }
}
