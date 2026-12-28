// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments on orders without a document, listed by the server on the business's own days.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/order_payments_left_out.dart';

/// Reads the list from `order_payments_left_out_v1`.
class SupabaseOrderPaymentsLeftOut implements OrderPaymentsLeftOutReader {
  const SupabaseOrderPaymentsLeftOut(this._client);

  final SupabaseClient _client;

  @override
  Future<List<OrderPaymentLeftOut>> read(OrderPaymentsPeriod period) async {
    final rows = await _client.rpc<List<Object?>>(
      'order_payments_left_out_v1',
      params: {'p_workspace_id': period.workspaceId, 'p_start': isoDay(period.from), 'p_end': isoDay(period.to)},
    );
    return [
      for (final row in rows) OrderPaymentLeftOut.fromJson(JsonReader.of(row, context: 'order_payments_left_out_v1')),
    ];
  }
}
