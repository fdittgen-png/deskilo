// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- the classes that occupy placed rooms, read from place_class_spans (1110): one read per window.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/places/place_class_span.dart';

class SupabasePlaceClassSpans implements PlaceClassSpansReader {
  const SupabasePlaceClassSpans(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PlaceClassSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    final rows = await _client.rpc<List<Object?>>(
      'place_class_spans',
      params: {
        'p_workspace_id': workspaceId,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
      },
    );
    return [
      for (final row in rows)
        if (row is Map<String, Object?>)
          if (JsonReader.of(row, context: 'place_class_spans') case final r)
            PlaceClassSpan(
              placeKind: PlaceKind.of(r.string('place_kind')),
              placeId: r.string('place_id'),
              startsAt: DateTime.parse(r.string('starts_at')),
              endsAt: DateTime.parse(r.string('ends_at')),
              title: r.stringOr('title'),
            ),
    ];
  }
}
