// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 -- the installation's own flags on the server: installation_features_v1 (1133). Since #4758 the app switches none
// of them itself: the only one left, the personal shell, is the operator's.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/installation_features.dart';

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
}
