// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- goods leave on a delivery of their own: an issued invoice or an
// accepted quote keeps each goods line's quantity as what is left to deliver,
// and a delivery (deliver_goods_v1, 1068) takes part or all of it out. What is
// left, and whether a typed delivery may be sent, are decided here first; the
// server decides again.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show CommercialLineV1, CommercialSupply, InvoiceLine;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity, JsonReader;

import '../../../core/format/decimal_input.dart' show exactQuantityFromInput;
import 'standalone_invoice.dart' show StandaloneLine;

/// What a delivery is made from. The wire word is [wire].
enum GoodsDeliverySource {
  invoice('invoice'),
  quote('quote'),

  /// #4623 SO4 -- a confirmed or invoiced sales order.
  order('order');

  const GoodsDeliverySource(this.wire);
  final String wire;

  static GoodsDeliverySource? fromWire(String raw) =>
      values.where((s) => s.wire == raw).firstOrNull;
}

/// A goods line of the document, as the document states it.
typedef GoodsLine = ({String lineId, String label, ExactQuantity quantity});

/// The goods lines of an invoice's or a quote's lines: the ones the server delivers (supply goods, with their line id).
List<GoodsLine> goodsLinesOf(Iterable<InvoiceLine> lines) => [
  for (final l in lines)
    if (l.commercial case final CommercialLineV1 c
        when c.supply == CommercialSupply.goods && c.lineId.isNotEmpty)
      if (ExactQuantity.tryParse(c.quantity.text).value case final q?)
        (lineId: c.lineId, label: l.label, quantity: q),
];

/// The goods lines of a quote's revision (its lines as the editor keeps them): supplied as goods, with their line id.
List<GoodsLine> goodsLinesOfQuote(Iterable<StandaloneLine> lines) => [
  for (final l in lines)
    if (CommercialSupply.fromWire(l.supply) == CommercialSupply.goods &&
        (l.lineId ?? '').isNotEmpty)
      if (exactQuantityFromInput(l.quantity, grouping: false).value
          case final q?)
        (lineId: l.lineId!, label: l.description, quantity: q),
];

/// A goods line with what was delivered of it and what is left.
class DeliverableLine {
  const DeliverableLine({
    required this.lineId,
    required this.label,
    required this.ordered,
    required this.delivered,
  });

  final String lineId;
  final String label;
  final ExactQuantity ordered;
  final ExactQuantity delivered;

  ExactQuantity get left =>
      delivered >= ordered ? ExactQuantity.zero : ordered - delivered;
  bool get done => left.isZero;
}

/// One delivery: when, and how much of each line.
class GoodsDelivery {
  const GoodsDelivery({
    required this.id,
    required this.deliveredAt,
    required this.lines,
  });

  final String id;
  final DateTime deliveredAt;

  /// Line id -> quantity delivered.
  final Map<String, ExactQuantity> lines;
}

/// The goods lines of a document with what its deliveries took out of each.
List<DeliverableLine> deliverableLines(
  Iterable<GoodsLine> lines,
  Iterable<GoodsDelivery> deliveries,
) {
  final delivered = <String, ExactQuantity>{};
  for (final d in deliveries) {
    for (final MapEntry(:key, :value) in d.lines.entries) {
      delivered[key] = (delivered[key] ?? ExactQuantity.zero) + value;
    }
  }
  return [
    for (final l in lines)
      DeliverableLine(
        lineId: l.lineId,
        label: l.label,
        ordered: l.quantity,
        delivered: delivered[l.lineId] ?? ExactQuantity.zero,
      ),
  ];
}

/// Why a typed quantity cannot be delivered.
enum DeliveryLineProblem { malformed, negative, moreThanLeft }

/// What a typed delivery says: the quantities to send, or each line's problem. A blank or zero line is left out; a
/// delivery with no line left is [empty].
class DeliveryDraftOutcome {
  const DeliveryDraftOutcome({this.lines = const {}, this.problems = const {}});

  final Map<String, ExactQuantity> lines;
  final Map<String, DeliveryLineProblem> problems;

  bool get empty => lines.isEmpty && problems.isEmpty;
  bool get ok => problems.isEmpty && lines.isNotEmpty;
}

/// Checks what was typed per line ([typed]: line id -> text) against what is left.
DeliveryDraftOutcome checkDelivery(
  List<DeliverableLine> lines,
  Map<String, String> typed,
) {
  final send = <String, ExactQuantity>{};
  final problems = <String, DeliveryLineProblem>{};
  for (final line in lines) {
    final text = (typed[line.lineId] ?? '').trim();
    if (text.isEmpty) continue;
    final parsed = exactQuantityFromInput(text, grouping: false, allowNegative: true).value;
    if (parsed == null) {
      problems[line.lineId] = DeliveryLineProblem.malformed;
    } else if (parsed.isNegative) {
      problems[line.lineId] = DeliveryLineProblem.negative;
    } else if (parsed > line.left) {
      problems[line.lineId] = DeliveryLineProblem.moreThanLeft;
    } else if (!parsed.isZero) {
      send[line.lineId] = parsed;
    }
  }
  return DeliveryDraftOutcome(lines: send, problems: problems);
}

/// The quantities of a delivery as deliver_goods_v1 reads them.
List<Map<String, Object?>> deliveryLinesJson(
  Map<String, ExactQuantity> lines,
) => [
  for (final MapEntry(:key, :value) in lines.entries)
    {'line_id': key, 'quantity': value.text},
];

/// What deliver_goods_v1 answered.
class DeliveryMade {
  const DeliveryMade({required this.deliveryId, required this.replayed});

  factory DeliveryMade.fromAnswer(Object? answer) {
    final r = JsonReader.of(answer, context: 'goods_delivery');
    return DeliveryMade(
      deliveryId: r.string('delivery_id'),
      replayed: r.boolOr('replayed', fallback: false),
    );
  }

  final String deliveryId;
  final bool replayed;
}

/// The deliveries of a document and the delivery command.
abstract interface class GoodsDeliveryPort {
  /// The deliveries of [sourceId], oldest first; an invoice's include those of the quote it was converted from.
  Future<List<GoodsDelivery>> deliveries(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId,
  );

  /// Delivers [lines]; the same [requestId] again answers the same delivery and moves nothing.
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
  });
}
