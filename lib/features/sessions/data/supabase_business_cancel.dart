// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business's cancel sheet through the server (1237): its offer (`session_business_cancel_offer_v1`) and the
// cancellation with its compensation (`session_cancel_for_business_v1`). The side that cancels is the server's to know.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/business_cancel.dart';

/// The [BusinessCancelPort] of a signed-in business.
class SupabaseBusinessCancel implements BusinessCancelPort {
  const SupabaseBusinessCancel(this._client);

  final SupabaseClient _client;

  @override
  Future<BusinessCancelOffer> offer(String workspaceId, {required String bookingId}) async => BusinessCancelOffer.fromJson(
    await _client.rpc<Object?>(
      'session_business_cancel_offer_v1',
      params: {'p_workspace_id': workspaceId, 'p_booking_id': bookingId},
    ),
  );

  @override
  Future<BusinessCancelAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required int compensationMinor,
  }) async => BusinessCancelAnswer.fromJson(
    await _client.rpc<Object?>(
      'session_cancel_for_business_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_booking_id': bookingId,
        'p_compensation_minor': compensationMinor,
      },
    ),
  );
}
