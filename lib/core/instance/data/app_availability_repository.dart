// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the availability receipts, read and recorded through the
// installation the app is signed in to (migration 1051): the platform owner's
// data, as `is_platform_owner` is asked of the same client.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/app_failure_from.dart';
import '../app_availability.dart';
import 'app_availability_rows.dart';

class SupabaseAppAvailabilityRepository implements AppAvailabilityRepository {
  SupabaseAppAvailabilityRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AppAvailability> read() async =>
      appAvailabilityFromJson(await _call('app_availability_v1'));

  @override
  Future<AppReceiptRecorded> record(AppReceiptDraft draft) async =>
      appReceiptRecordedFromJson(
        await _call(
          'record_app_availability_v1',
          appReceiptRecordParams(draft),
        ),
      );

  /// The answer of [fn]; whatever fails is the app's failure.
  Future<Object?> _call(String fn, [Map<String, Object?>? params]) async {
    try {
      return await _client.rpc<Object?>(fn, params: params);
    } on Object catch (e, st) {
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
  }
}

/// The arguments of `record_app_availability_v1` for [draft].
@visibleForTesting
Map<String, Object?> appReceiptRecordParams(AppReceiptDraft draft) => {
  'p_number': draft.number,
  'p_channel': draft.channel?.wire,
  'p_since': switch (draft.since) {
    final since? => isoDay(since),
    null => null,
  },
  'p_evidence': draft.evidence.trim(),
  'p_corrects': draft.correctsId,
};
