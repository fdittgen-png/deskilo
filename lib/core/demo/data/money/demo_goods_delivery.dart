// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the Demo's goods deliveries, as deliver_goods_v1 keeps them (1068): a delivery takes a goods line of an issued
// invoice out of the business's store, never more than is left of the line; the same request answers the same delivery.
// In the Demo a delivery is made from an invoice; a quote's goods are delivered once it is invoiced.
import 'package:deskilo/features/money/domain/goods_delivery.dart';
import 'package:deskilo/features/money/domain/goods_delivery_refusal.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../demo_money.dart';

class DemoGoodsDelivery implements GoodsDeliveryPort {
  DemoGoodsDelivery(this._money, this._goods, this._now);

  final DemoMoney _money;
  final DemoInvoiceGoods? Function() _goods;
  final DateTime Function() _now;

  final List<({String sourceId, GoodsDelivery delivery})> _made = [];
  final Map<String, DeliveryMade> _requests = {};

  /// What the deliveries of [invoiceId] took out of [lineId].
  ExactQuantity deliveredOf(String invoiceId, String lineId) => _made
      .where((m) => m.sourceId == invoiceId)
      .map((m) => m.delivery.lines[lineId] ?? ExactQuantity.zero)
      .fold(ExactQuantity.zero, (a, b) => a + b);

  @override
  Future<List<GoodsDelivery>> deliveries(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId,
  ) async => [
    for (final m in _made)
      if (m.sourceId == sourceId) m.delivery,
  ];

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
  }) async {
    if (_requests[requestId] case final made?) {
      return DeliveryMade(deliveryId: made.deliveryId, replayed: true);
    }
    final invoice = source == GoodsDeliverySource.invoice
        ? _money.invoices
              .where((i) => i.id == sourceId && !i.isVoided)
              .firstOrNull
        : null;
    if (invoice == null || lines.isEmpty) {
      throw _refused(GoodsDeliveryRefusal.notDeliverable);
    }
    final open = deliverableLines(
      goodsLinesOf(invoice.lines),
      await deliveries(workspaceId, source, sourceId),
    );
    final sold = <({int n, String itemId, ExactQuantity quantity})>[];
    for (final MapEntry(:key, :value) in lines.entries) {
      final line = open.where((l) => l.lineId == key).firstOrNull;
      if (line == null || value.isZero || value.isNegative) {
        throw _refused(GoodsDeliveryRefusal.notDeliverable);
      }
      if (value > line.left) throw _refused(GoodsDeliveryRefusal.moreThanLeft);
      final n = invoice.lines.indexWhere(
        (l) =>
            l.commercial is CommercialLineV1 &&
            (l.commercial! as CommercialLineV1).lineId == key,
      );
      // the item the line sells, as its draft named it; the store counts the item's inventory unit, as the issue did
      final item = _money.standaloneInvoiceCommands.goodsLineOf(
        invoice.id,
        key,
      );
      if (item != null) {
        final out =
            _goods()?.inInventoryUnit(item.itemId, item.unitCode, value) ??
            value;
        sold.add((n: n + 1, itemId: item.itemId, quantity: out));
      }
    }
    final id = 'demo-delivery-${_made.length + 1}';
    if (sold.isNotEmpty) await _goods()?.sellOnInvoice(invoice.id, sold);
    _made.add((
      sourceId: sourceId,
      delivery: GoodsDelivery(
        id: id,
        deliveredAt: _now(),
        lines: Map.of(lines),
      ),
    ));
    return _requests[requestId] = DeliveryMade(deliveryId: id, replayed: false);
  }

  static PostgrestException _refused(GoodsDeliveryRefusal r) =>
      PostgrestException(message: 'refused', code: r.code);
}

final _deliveries = Expando<DemoGoodsDelivery>('demo goods deliveries');

/// The deliveries of one Demo business's money: one book for the session, whichever screen reads it.
DemoGoodsDelivery demoGoodsDeliveryOf(
  DemoMoney money,
  DemoInvoiceGoods? Function() goods,
  DateTime Function() now,
) => _deliveries[money] ??= DemoGoodsDelivery(money, goods, now);
