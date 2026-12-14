// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- the DSFinV-K export's reads and record on the server (counter_dsfinvk_period_v1, counter_dsfinvk_record_v1,
// counter_tse_registration_v1). A refusal is thrown as the server sent it.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/dsfinvk/dsfinvk_period.dart';
import '../domain/dsfinvk/dsfinvk_port.dart';

class SupabaseDsfinvk implements DsfinvkPort {
  SupabaseDsfinvk(this._client);

  final SupabaseClient _client;

  @override
  Future<DsfinvkPeriod> period(String workspaceId, {required DateTime from, required DateTime to}) async =>
      DsfinvkPeriod.fromJson(await _client.rpc<Object?>('counter_dsfinvk_period_v1', params: {
        'p_workspace_id': workspaceId,
        'p_from': dsfinvkDay(from),
        'p_to': dsfinvkDay(to),
      }));

  @override
  Future<DsfinvkRecorded> record(String workspaceId, DsfinvkExportFacts export) async {
    final out = await _client.rpc<Object?>('counter_dsfinvk_record_v1', params: {
      'p_workspace_id': workspaceId,
      'p_from': dsfinvkDay(export.from),
      'p_to': dsfinvkDay(export.to),
      'p_versions': [for (final v in export.versions) v.id],
      'p_sha256': export.sha256,
      'p_bytes': export.bytes,
      'p_files': export.files,
      'p_provider_export': export.providerExport,
    });
    return (repeated: out is Map && out['repeated'] == true);
  }

  @override
  Future<TseRegistration> registration(String workspaceId) async =>
      TseRegistration.fromJson(await _client.rpc<Object?>('counter_tse_registration_v1', params: {'p_workspace_id': workspaceId}));
}
