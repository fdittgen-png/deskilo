// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3732 (K5) -- the availability receipts, read and recorded through the
// installation the app is signed in to (migration 1051): the platform owner's
// data, as `is_platform_owner` is asked of the same client.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/app_failure_from.dart';
import '../app_availability.dart';

class SupabaseAppAvailabilityRepository implements AppAvailabilityRepository {
  SupabaseAppAvailabilityRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AppAvailability> read() async {
    try {
      return AppAvailability.fromJson(
        await _client.rpc<Object?>('app_availability_v1'),
      );
    } on PostgrestException catch (e, st) {
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
  }

  @override
  Future<AppReceiptRecorded> record(AppReceiptDraft draft) async {
    final Object? answer;
    try {
      answer = await _client.rpc<Object?>(
        'record_app_availability_v1',
        params: appReceiptRecordParams(draft),
      );
    } on PostgrestException catch (e, st) {
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
    return _recordedFrom(answer);
  }
}

/// The arguments of `record_app_availability_v1` for [draft].
@visibleForTesting
Map<String, Object?> appReceiptRecordParams(AppReceiptDraft draft) => {
  'p_number': draft.number,
  'p_channel': draft.channel?.wire,
  'p_since': draft.since == null ? null : appReceiptDayWire(draft.since!),
  'p_evidence': draft.evidence.trim(),
  'p_corrects': draft.correctsId,
};

/// What `record_app_availability_v1` answered.
AppReceiptRecorded _recordedFrom(Object? answer) {
  if (answer is! Map || answer['receipt_id'] is! String) {
    throw const FormatException('record_app_availability_v1: no receipt id');
  }
  final earliest = answer['earliest'];
  return (
    receiptId: answer['receipt_id'] as String,
    earliest: earliest is String ? DateTime.tryParse(earliest) : null,
  );
}
