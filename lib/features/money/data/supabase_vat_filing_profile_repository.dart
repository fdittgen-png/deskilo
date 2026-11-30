// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- the VAT filing profiles of a business, read from the table and kept through the two commands (1038).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/vat_filing_profile.dart';

class SupabaseVatFilingProfileRepository implements VatFilingProfileRepository {
  SupabaseVatFilingProfileRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<VatFilingProfile>> profiles(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'vat_filing_profiles',
      build: () => _client
          .from('vat_filing_profiles')
          .select('id, country_code, valid_from, tax_office, tax_office_code, tax_number, period, facts, retired_at')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    return [for (final row in rows) VatFilingProfile.fromJson(row)];
  }

  @override
  Future<VatFilingProfile> save(String workspaceId, {required String countryCode, required VatFilerProfile facts, required String requestId}) async {
    final raw = await _client.rpc<Object?>('vat_filing_profile_save_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_profile': vatFilingProfileWire(countryCode, facts),
    });
    return VatFilingProfile.fromJson(raw);
  }

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    await _client.rpc<Object?>('vat_filing_profile_retire_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': id,
      'p_retired': retired,
    });
  }
}
