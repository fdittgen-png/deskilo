// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The move of a business on its own server: how far it is, and the owner's yes.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../domain/business_move.dart';

/// Speaks to the server the business is on.
class SupabaseBusinessMoveRepository implements BusinessMoveRepository {
  const SupabaseBusinessMoveRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<BusinessMove?> move(String workspaceId) async {
    try {
      return BusinessMove.fromJson(await _client.rpc<Object?>('business_move_v1', params: {'p_workspace_id': workspaceId}));
    } on PostgrestException catch (e) {
      // trace-exempt: a server from before the move has no such function, and the page says so
      if (isMissingFunction(e)) return null;
      rethrow;
    }
  }

  // the answer holds the release once there is one, so it is dropped here: the page reads it by itself
  @override
  Future<void> agree(String workspaceId, NewServerPlace place) =>
      _client.rpc<Object?>('business_move_agree_v1', params: {'p_workspace_id': workspaceId, 'p_place': place.toJson()});
}
