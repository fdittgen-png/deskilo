// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- when the placed rooms are booked, read from room_booked_spans (1109): one read per planner week.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/room_booked_span.dart';

class SupabaseRoomBookedSpans implements RoomBookedSpansReader {
  const SupabaseRoomBookedSpans(this._client);

  final SupabaseClient _client;

  @override
  Future<List<RoomBookedSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await _client.rpc<List<Object?>>(
      'room_booked_spans',
      params: {
        'p_workspace_id': workspaceId,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
      },
    );
    return [
      for (final row in rows)
        if (row is Map<String, Object?>)
          if (JsonReader.of(row, context: 'room_booked_spans') case final r)
            RoomBookedSpan(
              roomId: r.string('room_id'),
              startsAt: DateTime.parse(r.string('starts_at')),
              endsAt: DateTime.parse(r.string('ends_at')),
            ),
    ];
  }
}
