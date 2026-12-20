// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door check-in on the server (session_check_in_door_v1). A command is never retried here: the commands resend it
// with the same request id after a lost answer, and the server replays its first answer instead of acting twice.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/session_door.dart';

/// The door check-in through the business's server; used by the door screen of the wall tablet.
class SupabaseSessionDoor implements SessionDoorPort {
  SupabaseSessionDoor(this._client);

  final SupabaseClient _client;

  /// Sends the badge as read; the server hashes it and never stores the token itself.
  @override
  Future<DoorCheckIn> checkIn(
    String workspaceId, {
    required String requestId,
    required String badgeToken,
  }) async => DoorCheckIn.fromJson(
    await _client.rpc<Object?>(
      'session_check_in_door_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_badge_token': badgeToken,
      },
    ),
  );
}
