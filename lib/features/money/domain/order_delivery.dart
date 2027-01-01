// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an order delivered and what is left of it, as the server tells it: the state of the whole order, each goods line
// with its figures and whether a part of it may leave, and the lines with something left across every order.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonReader;
import 'package:meta/meta.dart';

import 'sales_policy.dart';

// what an order delivered and what it still needs are read together
export 'order_supply.dart';

/// How much of an order's goods left.
enum OrderDeliveryState {
  none,
  partial,
  complete,

  /// A state this app does not know: [OrderDelivery.stateWord] keeps the server's word, and nothing is delivered on it.
  unknown;

  /// The state [wire] names: [none] when the server names none, [unknown] for a word this app does not know.
  static OrderDeliveryState of(String? wire) => wire == null ? none : values.asNameMap()[wire] ?? unknown;
}

/// One goods line of an order: what was ordered, what left and what is left, and whether a part of it may leave.
@immutable
class OrderDeliveryLine {
  const OrderDeliveryLine({
    required this.lineId,
    required this.ordered,
    required this.delivered,
    required this.left,
    this.credited,
    this.partial = PartialDelivery.standard,
    this.together = false,
  });

  /// Reads one line of `delivery.lines` or one row of `order_backlog_v1`.
  factory OrderDeliveryLine.fromJson(JsonReader r) => OrderDeliveryLine(
    lineId: r.string('line_id'),
    ordered: ExactQuantity.parse(r.string('ordered')),
    delivered: ExactQuantity.parse(r.string('delivered')),
    left: ExactQuantity.parse(r.string('left')),
    credited: switch (r.stringOrNull('credited')) {
      final quantity? => ExactQuantity.parse(quantity),
      null => null,
    },
    partial: PartialDelivery.fromJson(r),
    together: r.isTrue('together'),
  );

  final String lineId;
  final ExactQuantity ordered;
  final ExactQuantity delivered;
  final ExactQuantity left;

  /// What a credit note took before it left, so it is not in [left]; null from a server that does not say it.
  final ExactQuantity? credited;

  /// Whether a part of the line may leave, and which level says so.
  final PartialDelivery partial;

  /// The whole order is stopped: the line leaves in the one delivery that takes every other such line too.
  final bool together;
}

/// The delivery of an order: its state and its goods lines, in the order's sequence.
@immutable
class OrderDelivery {
  const OrderDelivery({required this.state, this.stateWord, required this.lines});

  /// Reads the `delivery` of an order; null when the order delivers no goods (or from a server that does not say).
  static OrderDelivery? fromJson(JsonReader? r) => r == null
      ? null
      : OrderDelivery(
          state: OrderDeliveryState.of(r.stringOrNull('state')),
          stateWord: r.stringOrNull('state'),
          lines: r.objects('lines', OrderDeliveryLine.fromJson),
        );

  final OrderDeliveryState state;

  /// The server's own word for [state], which says what an unknown state is; null when it was not read from a server.
  final String? stateWord;
  final List<OrderDeliveryLine> lines;

  /// The line [lineId]; null when it delivers no goods.
  OrderDeliveryLine? line(String lineId) => lines.where((l) => l.lineId == lineId).firstOrNull;
}

/// A line of an order with something left to deliver.
@immutable
class OrderBacklogLine {
  const OrderBacklogLine({
    required this.orderId,
    required this.reference,
    required this.subjectId,
    required this.description,
    required this.unitLabel,
    required this.requestedOn,
    required this.line,
  });

  /// Reads one row of `order_backlog_v1`.
  factory OrderBacklogLine.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'order backlog');
    return OrderBacklogLine(
      orderId: r.string('order_id'),
      reference: r.stringOr('reference'),
      subjectId: r.string('subject_id'),
      description: r.stringOr('description'),
      unitLabel: r.objectOrNull('unit')?.stringOr('label') ?? '',
      requestedOn: switch (r.stringOrNull('requested_on')) {
        final day? => DateTime.tryParse(day),
        null => null,
      },
      line: OrderDeliveryLine.fromJson(r),
    );
  }

  final String orderId;

  /// The order's number.
  final String reference;

  /// The customer who ordered.
  final String subjectId;
  final String description;
  final String unitLabel;

  /// The day the line is wanted by; null: none was asked.
  final DateTime? requestedOn;

  /// The line's figures.
  final OrderDeliveryLine line;
}
