// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The open class places of a business read from the server, retried on a dropped connection as every other read is.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/retry.dart';
import '../domain/open_places.dart';

/// The [OpenPlacesPort] of a signed-in business.
class SupabaseOpenPlaces implements OpenPlacesPort {
  const SupabaseOpenPlaces(this._client);

  final SupabaseClient _client;

  @override
  Future<List<OpenPlaces>> open(String workspaceId) async {
    final rows = await retryTransient(
      'session_open_places_v1',
      () => _client.rpc<Object?>(
        'session_open_places_v1',
        params: {'p_workspace_id': workspaceId},
      ),
    );
    return [for (final row in rows as List) OpenPlaces.fromRow(row)];
  }
}
