// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity, JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/goods_delivery.dart';

/// #4561 -- the deliveries of an invoice or a quote, read from their tables (members who issue invoices or see the
/// finances read them), and the delivery command. A refusal is thrown as the server sent it; an answer of the wrong
/// shape throws.
class SupabaseGoodsDelivery implements GoodsDeliveryPort {
  SupabaseGoodsDelivery(this._client);

  final SupabaseClient _client;

  @override
  Future<List<GoodsDelivery>> deliveries(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId,
  ) async {
    // an invoice made from a quote counts what was delivered from the quote before it existed
    final sources = <String>[sourceId];
    if (source == GoodsDeliverySource.invoice) {
      final conversions = await _client
          .from('customer_quote_conversions')
          .select('quote_id')
          .eq('workspace_id', workspaceId)
          .eq('invoice_id', sourceId);
      sources.addAll([
        for (final c in conversions)
          JsonReader.of(c, context: 'quote_conversion').string('quote_id'),
      ]);
    }
    final rows = await _client
        .from('goods_deliveries')
        .select('id, delivered_at')
        .eq('workspace_id', workspaceId)
        .inFilter('source_id', sources)
        .order('delivered_at', ascending: true);
    if (rows.isEmpty) return const [];
    final ids = [
      for (final r in rows)
        JsonReader.of(r, context: 'goods_delivery').string('id'),
    ];
    final lines = await _client
        .from('goods_delivery_lines')
        .select('delivery_id, line_id, quantity')
        .eq('workspace_id', workspaceId)
        .inFilter('delivery_id', ids);
    final byDelivery = <String, Map<String, ExactQuantity>>{};
    for (final l in lines) {
      final r = JsonReader.of(l, context: 'goods_delivery_line');
      (byDelivery[r.string('delivery_id')] ??= {})[r.string('line_id')] =
          ExactQuantity.parse('${r.raw('quantity')}');
    }
    return [
      for (final row in rows)
        GoodsDelivery(
          id: JsonReader.of(row, context: 'goods_delivery').string('id'),
          deliveredAt: JsonReader.of(
            row,
            context: 'goods_delivery',
          ).dateTime('delivered_at'),
          lines:
              byDelivery[JsonReader.of(
                row,
                context: 'goods_delivery',
              ).string('id')] ??
              const {},
        ),
    ];
  }

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
  }) async {
    try {
      return DeliveryMade.fromAnswer(
        await _client.rpc<Object?>(
          'deliver_goods_v1',
          params: {
            'p_workspace_id': workspaceId,
            'p_source_kind': source.wire,
            'p_source_id': sourceId,
            'p_lines': deliveryLinesJson(lines),
            'p_request_id': requestId,
          },
        ),
      );
    } on PostgrestException catch (e, stack) {
      TraceLogger.instance.warn(
        'money',
        'a delivery was refused',
        error: e,
        stackTrace: stack,
      );
      rethrow;
    }
  }
}
