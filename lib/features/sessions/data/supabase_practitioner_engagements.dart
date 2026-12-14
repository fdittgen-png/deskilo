// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- a practitioner's engagements, read through session_practitioner_engagements_v1 (1187): the word and the dates to
// whoever reads the practitioners, the member with the pay right, the supplier with the purchases right. They are written
// with the practitioner, by its save (supabase_session_resources.dart).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/practitioner_engagements.dart';

class SupabasePractitionerEngagements implements PractitionerEngagementReader {
  SupabasePractitionerEngagements(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PractitionerEngagement>> engagements(
    String workspaceId,
    String practitionerId,
  ) async {
    final rows = await _client.rpc<Object?>(
      'session_practitioner_engagements_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_practitioner_id': practitionerId,
      },
    );
    return [
      for (final row in (rows as List<Object?>?) ?? const [])
        PractitionerEngagement.fromJson(row),
    ];
  }
}
