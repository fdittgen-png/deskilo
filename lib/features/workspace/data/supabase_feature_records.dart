// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/feature_records.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_feature_keys.dart';

/// Asks the server how many records of a function stay stored (feature_records_v1).
class SupabaseFeatureRecords implements FeatureRecordsReader {
  /// Reads with [_client], as the person who is signed in.
  const SupabaseFeatureRecords(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<WorkspaceFeature, int>> count(String workspaceId, Set<WorkspaceFeature> features) async {
    final json = await _client.rpc<Object?>(
      'feature_records_v1',
      params: {
        'p_workspace': workspaceId,
        'p_keys': [for (final feature in features) feature.dbKey],
      },
    );
    return _featureRecordsOf(json);
  }
}

/// The numbers in an answer of feature_records_v1. A function this app does not know is left out: it was not asked for.
Map<WorkspaceFeature, int> _featureRecordsOf(Object? json) {
  final counted = <WorkspaceFeature, int>{};
  for (final line in json as List? ?? const []) {
    final reader = JsonReader.of(line, context: 'feature records');
    if (workspaceFeatureOfKey(reader.string('feature')) case final feature?) {
      counted[feature] = reader.integer('records');
    }
  }
  return counted;
}
