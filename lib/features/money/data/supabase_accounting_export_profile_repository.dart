// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4532 -- the accounting export profiles of a business, read from the table and kept through the two commands (1024).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/accounting_export_profile.dart';

class SupabaseAccountingExportProfileRepository implements AccountingExportProfileRepository {
  SupabaseAccountingExportProfileRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AccountingExportProfile>> profiles(String workspaceId) async {
    final rows = await fetchAllPages(
      table: 'accounting_export_profiles',
      build: () => _client
          .from('accounting_export_profiles')
          .select('id, issuer_site_id, target, format_id, settings, retired_at')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    return [for (final row in rows) AccountingExportProfile.fromJson(row)];
  }

  @override
  Future<AccountingExportProfile> save(
    String workspaceId, {
    String? id,
    String? siteId,
    String target = 'datev',
    String formatId = datevProfileFormat,
    required DatevProfileSettings settings,
    required String requestId,
  }) async {
    final raw = await _client.rpc<Object?>('accounting_export_profile_save_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_profile': <String, Object?>{
        'id': ?id,
        if (id == null) ...{'site_id': siteId, 'target': target, 'format_id': formatId},
        'settings': settings.toJson(),
      },
    });
    return AccountingExportProfile.fromJson(raw);
  }

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    await _client.rpc<Object?>('accounting_export_profile_retire_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': id,
      'p_retired': retired,
    });
  }
}
