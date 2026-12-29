// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the seller of a shared order says it ships, as the buyer reads it: its days, its deliveries, and what of them is
// still on its way. Nothing of it is a receipt.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonReader;
import 'package:meta/meta.dart';

import 'purchase_match.dart' show orderQuantityOf;

/// What the seller ships of one line of the purchase order, by its [lineNo].
typedef ShippedLine = ({
  int lineNo,
  DateTime? shipsOn,
  ExactQuantity shipped,
  ExactQuantity onTheWay,
  ExactQuantity proposed,
});

/// How much of the line [lineNo] left on one delivery, and how much of that went back to the seller.
typedef SentLine = ({int lineNo, ExactQuantity quantity, ExactQuantity takenBack});

/// One delivery of the seller.
@immutable
class SentDelivery {
  const SentDelivery({
    required this.number,
    required this.deliveredOn,
    this.carrier = '',
    this.trackingCode = '',
    this.leftOut = 0,
    this.takenBack = false,
    this.lines = const [],
  });

  /// Reads one entry of the shipment's deliveries.
  factory SentDelivery.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 delivery');
    return SentDelivery(
      number: r.integer('number'),
      deliveredOn: r.dateTimeOrNull('delivered_on'),
      carrier: r.stringOr('carrier_name'),
      trackingCode: r.stringOr('tracking_code'),
      leftOut: r.intOrNull('left_out') ?? 0,
      takenBack: r.isTrue('taken_back'),
      lines: [
        for (final l in r.listOrAbsent('lines'))
          if (JsonReader.of(l, context: 'counterparts_v1 delivered line') case final e)
            (
              lineNo: e.integer('line_no'),
              quantity: orderQuantityOf(e.raw('quantity')),
              takenBack: orderQuantityOf(e.raw('taken_back')),
            ),
      ],
    );
  }

  /// Its place among the deliveries of this order, from one.
  final int number;
  final DateTime? deliveredOn;

  /// Who carries it; empty while the seller said nobody.
  final String carrier;

  /// The code it is followed by; empty while the seller said none.
  final String trackingCode;

  /// How many of its lines are not on the purchase order.
  final int leftOut;

  /// Whether all of it went back to the seller.
  final bool takenBack;
  final List<SentLine> lines;
}

/// All the seller says of the shipment of one order.
@immutable
class CounterpartShipment {
  const CounterpartShipment({this.shipsOn, this.lines = const [], this.deliveries = const [], this.variants = const {}});

  /// Reads the `shipment` of a row; null while the seller said nothing, and on a server that does not tell it.
  static CounterpartShipment? of(JsonReader? r) => r == null
      ? null
      : CounterpartShipment(
          shipsOn: r.dateTimeOrNull('ships_on'),
          lines: [
            for (final l in r.listOrAbsent('lines'))
              if (JsonReader.of(l, context: 'counterparts_v1 shipped line') case final e)
                (
                  lineNo: e.integer('line_no'),
                  shipsOn: e.dateTimeOrNull('ships_on'),
                  shipped: orderQuantityOf(e.raw('shipped')),
                  onTheWay: orderQuantityOf(e.raw('on_the_way')),
                  proposed: orderQuantityOf(e.raw('proposed')),
                ),
          ],
          deliveries: [for (final d in r.listOrAbsent('deliveries')) SentDelivery.fromJson(d)],
          variants: {
            for (final l in r.listOrAbsent('lines'))
              if (JsonReader.of(l, context: 'counterparts_v1 shipped line') case final e) e.integer('line_no'): e.stringOr('variant'),
          },
        );

  /// The day the order ships; null where the seller said none for the whole order.
  final DateTime? shipsOn;
  final List<ShippedLine> lines;

  /// The deliveries, the first one first.
  final List<SentDelivery> deliveries;

  /// What the variant of a line is called, by the number of the line: the ordered one, or the seller's where the order leaves it open.
  final Map<int, String> variants;

  /// Whether something that was sent has neither arrived nor gone back.
  bool get onTheWay => lines.any((l) => l.onTheWay > ExactQuantity.zero);

  /// What a receipt starts with, by the number of the line; empty while nothing is on its way, so that the form then
  /// starts as for any order.
  Map<int, ExactQuantity> get proposed => {
    for (final l in lines)
      if (l.proposed > ExactQuantity.zero) l.lineNo: l.proposed,
  };
}
