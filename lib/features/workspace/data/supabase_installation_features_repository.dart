// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 -- the installation's own flags on the server: installation_features_v1 / set_installation_feature_v1 (1135).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/installation_features.dart';
import '../domain/workspace_feature.dart';

class SupabaseInstallationFeaturesRepository
    implements InstallationFeaturesRepository {
  const SupabaseInstallationFeaturesRepository(this._client);

  final SupabaseClient _client;

  static Map<String, bool> _flags(Object? answer) => {
    if (answer is Map)
      for (final e in answer.entries)
        if (e.key is String && e.value is bool)
          e.key as String: e.value as bool,
  };

  @override
  Future<Map<String, bool>> read() async =>
      _flags(await _client.rpc<Object?>('installation_features_v1'));

  @override
  Future<Map<String, bool>> set(
    WorkspaceFeature feature, {
    required bool on,
  }) async => _flags(
    await _client.rpc<Object?>(
      'set_installation_feature_v1',
      params: {'p_key': feature.dbKey, 'p_on': on},
    ),
  );
}
