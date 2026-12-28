// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity, JsonReader, isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/delivery_facts.dart';
import '../domain/delivery_picks.dart' show DeliveryExtras;
import '../domain/document_handover.dart';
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
    // #4623 SO4 -- the chain counts together: an invoice its order's deliveries, an order its quote's and its invoice's
    final sources = <String>[sourceId, ...await _chain(workspaceId, source, sourceId)];
    if (source == GoodsDeliverySource.invoice) {
      final conversions = await fetchAllPages(
        table: 'customer_quote_conversions',
        build: () => _client
            .from('customer_quote_conversions')
            .select('quote_id')
            .eq('workspace_id', workspaceId)
            .eq('invoice_id', sourceId)
            .order('quote_id', ascending: true),
      );
      sources.addAll([
        for (final c in conversions)
          JsonReader.of(c, context: 'quote_conversion').string('quote_id'),
      ]);
    }
    final rows = await fetchAllPages(
      table: 'goods_deliveries',
      build: () => _client
          .from('goods_deliveries')
          .select('id, delivered_at, delivered_on, delivery_mode, ship_to, carrier_name, tracking_code')
          .eq('workspace_id', workspaceId)
          .inFilter('source_id', sources)
          .order('delivered_at', ascending: true)
          .order('id', ascending: true),
    );
    if (rows.isEmpty) return const [];
    final ids = [
      for (final r in rows)
        JsonReader.of(r, context: 'goods_delivery').string('id'),
    ];
    final lines = await fetchAllPages(
      table: 'goods_delivery_lines',
      build: () => _client
          .from('goods_delivery_lines')
          .select('delivery_id, line_id, quantity')
          .eq('workspace_id', workspaceId)
          .inFilter('delivery_id', ids)
          .order('delivery_id', ascending: true)
          .order('line_id', ascending: true),
    );
    final byDelivery = <String, Map<String, ExactQuantity>>{};
    for (final l in lines) {
      final r = JsonReader.of(l, context: 'goods_delivery_line');
      (byDelivery[r.string('delivery_id')] ??= {})[r.string('line_id')] =
          ExactQuantity.parse('${r.raw('quantity')}');
    }
    final (:again, :movements) = await _back(workspaceId, ids);
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'goods_delivery') case final r)
          GoodsDelivery(
            id: r.string('id'),
            deliveredAt: r.dateTime('delivered_at'),
            deliveredOn: switch (r.stringOrNull('delivered_on')) { final d? => DateTime.parse(d), null => null },
            lines: byDelivery[r.string('id')] ?? const {},
            again: again[r.string('id')] ?? const {},
            movements: movements[r.string('id')] ?? const [],
            handover: _handoverOf(r),
            carriage: DeliveryCarriage(
              carrier: r.stringOrNull('carrier_name') ?? '',
              trackingCode: r.stringOrNull('tracking_code') ?? '',
            ),
          ),
    ];
  }

  /// What of the deliveries [ids] came back to be sent again, per line, and the movements each left with.
  Future<({Map<String, Map<String, ExactQuantity>> again, Map<String, List<String>> movements})> _back(String workspaceId, List<String> ids) async {
    final answer = await _client.rpc<Object?>('goods_deliveries_back_v1', params: {'p_workspace_id': workspaceId, 'p_delivery_ids': ids});
    final again = <String, Map<String, ExactQuantity>>{};
    final movements = <String, List<String>>{};
    for (final raw in answer is List ? answer : throw StateError('goods_deliveries_back_v1 answered no list')) {
      final r = JsonReader.of(raw, context: 'goods_deliveries_back');
      final id = r.string('delivery_id');
      final quantity = ExactQuantity.parse(r.string('again'));
      if (quantity > ExactQuantity.zero) (again[id] ??= {})[r.string('line_id')] = quantity;
      (movements[id] ??= []).addAll([for (final m in r.list('movements')) '$m']);
    }
    return (again: again, movements: movements);
  }

  /// How the goods of the delivery [r] changed hands and where they went, in the shape a document's header has.
  static DocumentHandover _handoverOf(JsonReader r) => DocumentHandover.of({
    DocumentHandover.modeKey: r.stringOrNull('delivery_mode'),
    if (r.raw('ship_to') case final Map<Object?, Object?> to) DocumentHandover.addressesKey: {'delivery': to},
  });

  /// The other documents of [sourceId]'s chain whose deliveries count for it (1125's goods_delivered): an invoice's
  /// order; an order's quote and invoice.
  Future<List<String>> _chain(String workspaceId, GoodsDeliverySource source, String sourceId) async {
    switch (source) {
      case GoodsDeliverySource.quote:
        return const [];
      case GoodsDeliverySource.invoice:
        final orders = await fetchAllPages(
          table: 'customer_order_invoicings',
          build: () => _client
              .from('customer_order_invoicings')
              .select('order_id')
              .eq('workspace_id', workspaceId)
              .eq('invoice_id', sourceId)
              .order('order_id', ascending: true),
        );
        return [for (final o in orders) JsonReader.of(o, context: 'order_invoicing').string('order_id')];
      case GoodsDeliverySource.order:
        final orders = await fetchAllPages(
          table: 'customer_orders',
          build: () => _client
              .from('customer_orders')
              .select('origin_quote_id')
              .eq('workspace_id', workspaceId)
              .eq('id', sourceId)
              .order('id', ascending: true),
        );
        final invoices = await fetchAllPages(
          table: 'customer_order_invoicings',
          build: () => _client
              .from('customer_order_invoicings')
              .select('invoice_id')
              .eq('workspace_id', workspaceId)
              .eq('order_id', sourceId)
              .order('invoice_id', ascending: true),
        );
        return [
          for (final o in orders) ?JsonReader.of(o, context: 'order').stringOrNull('origin_quote_id'),
          for (final i in invoices) JsonReader.of(i, context: 'order_invoicing').string('invoice_id'),
        ];
    }
  }

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    // a refusal goes to the caller as the server sent it: the sheet words it and traces it
    return DeliveryMade.fromAnswer(
      await _client.rpc<Object?>(
        'deliver_goods_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_source_kind': source.wire,
          'p_source_id': sourceId,
          'p_lines': deliveryLinesJson(lines, extras.picks, extras.unitCodes),
          'p_request_id': requestId,
          // unsaid, the call is the one an earlier server takes too
          if (extras.day case final day?) 'p_day': isoDay(day),
          'p_place_id': ?extras.placeId,
        },
      ),
    );
  }

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => DeliveryFacts.fromJson(
    await _client.rpc<Object?>(
      'goods_delivery_facts_v1',
      params: {'p_workspace_id': workspaceId, 'p_source_kind': source.wire, 'p_source_id': sourceId},
    ),
  );

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {
    // a refusal goes to the caller as the server sent it, as a delivery's does
    await _client.rpc<Object?>(
      'set_delivery_tracking_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_delivery_id': deliveryId,
        'p_carrier_name': carriage.carrier,
        'p_tracking_code': carriage.trackingCode,
      },
    );
  }
}
