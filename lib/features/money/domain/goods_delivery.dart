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
import 'delivery_facts.dart';
import 'delivery_picks.dart' show DeliveryExtras, DeliveryPick;
import 'document_handover.dart' show DocumentHandover;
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
  DeliverableLine({
    required this.lineId,
    required this.label,
    required this.ordered,
    required this.delivered,
    ExactQuantity? again,
    ExactQuantity? credited,
  }) : again = again ?? ExactQuantity.zero,
       credited = credited ?? ExactQuantity.zero;

  final String lineId;
  final String label;
  final ExactQuantity ordered;
  final ExactQuantity delivered;

  /// How much came back to be sent again, over all deliveries.
  final ExactQuantity again;

  /// How much was credited before it left: it leaves no more.
  final ExactQuantity credited;

  /// How much of [left] is there because goods came back: none once others left for them.
  ExactQuantity get openAgain => again < left ? again : left;

  ExactQuantity get left => switch (ordered - delivered - credited) {
    final rest when rest.isNegative => ExactQuantity.zero,
    final rest => rest,
  };
  bool get done => left.isZero;
}

/// One delivery: when, how much of each line, how the goods changed hands and who carries them.
class GoodsDelivery {
  const GoodsDelivery({
    required this.id,
    required this.deliveredAt,
    required this.lines,
    this.deliveredOn,
    this.handover = const DocumentHandover(),
    this.carriage = const DeliveryCarriage(),
    this.again = const {},
    this.movements = const [],
  });

  final String id;
  final DateTime deliveredAt;

  /// The day the person said the goods left; null on a delivery that said none.
  final DateTime? deliveredOn;

  /// The day the record and the note name: the one said, else the one it was entered on.
  DateTime get day => deliveredOn ?? deliveredAt;

  /// Line id -> quantity delivered.
  final Map<String, ExactQuantity> lines;

  /// Line id -> how much of it came back and is sent again: it does not count as delivered. Empty when nothing did.
  final Map<String, ExactQuantity> again;

  /// The stock movements the goods left with, from which they are taken back; empty when the reader is told none.
  final List<String> movements;

  /// How the goods changed hands and the address they went to, as the document confirmed them; neither on a delivery from
  /// before.
  final DocumentHandover handover;

  /// Who carries the goods and the code to follow them by.
  final DeliveryCarriage carriage;
}

/// The last day the [deliveries] of a document say its goods left; null when there are none, and when one of them says no
/// day, since that one may have been the last.
DateTime? lastDeliveryDay(Iterable<GoodsDelivery> deliveries) {
  final days = [for (final d in deliveries) d.deliveredOn];
  if (days.contains(null)) return null;
  return days.nonNulls.fold(null, (last, day) => last == null || day.isAfter(last) ? day : last);
}

/// Who carries a delivery and the code it is followed by; either may be blank, which is none.
class DeliveryCarriage {
  const DeliveryCarriage({this.carrier = '', this.trackingCode = ''});

  /// The longest name and the longest code the server takes (set_delivery_tracking_v1).
  static const carrierMaxLength = 80;
  static const trackingCodeMaxLength = 64;

  final String carrier;
  final String trackingCode;
}

/// The goods lines of a document with what its deliveries took out of each; goods that came back to be sent again are open,
/// and what was [credited] before it left is not ([DeliveryFacts.credited]).
List<DeliverableLine> deliverableLines(
  Iterable<GoodsLine> lines,
  Iterable<GoodsDelivery> deliveries, [
  Map<String, ExactQuantity> credited = const {},
]) {
  final delivered = <String, ExactQuantity>{};
  final again = <String, ExactQuantity>{};
  for (final d in deliveries) {
    for (final MapEntry(:key, :value) in d.lines.entries) {
      final back = d.again[key] ?? ExactQuantity.zero;
      delivered[key] = (delivered[key] ?? ExactQuantity.zero) + value - back;
      again[key] = (again[key] ?? ExactQuantity.zero) + back;
    }
  }
  return [
    for (final l in lines)
      DeliverableLine(
        lineId: l.lineId,
        label: l.label,
        ordered: l.quantity,
        delivered: delivered[l.lineId] ?? ExactQuantity.zero,
        again: again[l.lineId] ?? ExactQuantity.zero,
        credited: credited[l.lineId],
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

/// The quantities of a delivery, with the lots and pieces named for each line and the customer's code of each of its units,
/// as deliver_goods_v1 reads them.
List<Map<String, Object?>> deliveryLinesJson(
  Map<String, ExactQuantity> lines, [
  Map<String, List<DeliveryPick>> picks = const {},
  Map<String, List<String>> unitCodes = const {},
]) => [
  for (final MapEntry(:key, :value) in lines.entries)
    {
      'line_id': key,
      'quantity': value.text,
      if (picks[key] case final named? when named.isNotEmpty) 'picks': [for (final p in named) p.toJson()],
      if (unitCodes[key] case final codes? when codes.isNotEmpty) 'unit_codes': codes,
    },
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

  /// What a delivery of [sourceId] needs to know: its days, its places, how its lines are tracked, and what left.
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId);

  /// Delivers [lines], with what [extras] says of the day, the place and the goods; the same [requestId] again answers the
  /// same delivery and moves nothing.
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  });

  /// Says who carries the delivery [deliveryId] and its code; the same said again changes nothing.
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage);
}
