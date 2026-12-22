// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An open class place settled on the server (`session_place_settle_v1`). Never retried here: the commands send a lost one
// again under the same request id.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/roster_payment.dart';

/// The [PlaceSettlementPort] of a signed-in business.
class SupabasePlaceSettlement implements PlaceSettlementPort {
  const SupabasePlaceSettlement(this._client);

  final SupabaseClient _client;

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) async {
    final answer = await _client.rpc<Object?>(
      'session_place_settle_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_booking_id': bookingId,
        'p_how': how.wire,
      },
    );
    return PlacePaidBy.fromJson(JsonReader.of(answer, context: 'session_place_settle_v1').raw('paid_by'));
  }
}
