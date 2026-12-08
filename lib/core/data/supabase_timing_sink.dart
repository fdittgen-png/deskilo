// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- the installation's door for form timings (`submit_trace_timings_v1`, 1127). Its answer is read; a refusal
// (an assistant's session, nobody signed in) arrives as the client's exception and the sender drops the batch.
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sends one batch of [rows] measured on the business [spaceId], with [meta] (device, launch, versions, platform).
class SupabaseTimingSink {
  const SupabaseTimingSink(this._client);

  final SupabaseClient _client;

  Future<String> submit(
    String spaceId,
    Map<String, Object> meta,
    List<Map<String, Object>> rows,
  ) async =>
      '${await _client.rpc<Object?>('submit_trace_timings_v1', params: {'p_space_id': spaceId, 'p_meta': meta, 'p_rows': rows})}';
}
