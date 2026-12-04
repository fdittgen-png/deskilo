// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the summary of every business a person runs, read on the personal client (`my_businesses_summary_v1`,
// 1082), retried on a dropped connection.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/businesses_summary.dart';

class SupabaseBusinessesSummary implements BusinessesSummaryPort {
  SupabaseBusinessesSummary(this._client);

  final SupabaseClient _client;

  @override
  Future<List<BusinessSummary>> read() async => businessSummariesOf(
    await retryTransient(
      'my_businesses_summary_v1',
      () => _client.rpc<Object?>('my_businesses_summary_v1'),
    ),
  );
}
