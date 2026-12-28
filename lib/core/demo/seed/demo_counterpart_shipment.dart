// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the seller of a shared order ships, told to its buyer in the Demo by the server's rules: the days go into the
// buyer's purchase order beside the day it wanted, the deliveries are kept with the shared order, and nothing of either is
// a receipt.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../data/fake_counterpart_rows.dart' show pairedLines;
import '../data/fake_counterparts.dart';
import '../data/money/demo_deliveries_domain.dart' show GoodsDelivery;
import '../data/money/demo_goods_delivery.dart';
import '../demo_fixture.dart';
import '../demo_space_orders.dart';
import '../demo_spaces.dart';
import 'demo_counterpart_documents.dart';
import 'purchasing/demo_purchasing_domain.dart';

/// Of one line: how much of what was refused went back, how much of that is sent again, and how much of all the buyer booked
/// went back.
typedef _WentBack = ({ExactQuantity refusedBack, ExactQuantity refusedAgain, ExactQuantity bookedBack});

/// The shipments of the Demo's shared orders, from the sellers' own books.
class DemoSharedShipments implements SharedOrderShipments {
  DemoSharedShipments(this._fixture);

  final DemoFixture _fixture;

  /// The buyer's order of [row]; null while there is none.
  PurchaseOrder? _purchase(SharedOrderRow row) => _fixture.stores
      .at(DemoSpaceKey.of(row.buyer))
      .orders
      .orders
      .byId(row.documents[CounterpartKind.purchaseOrder]);

  @override
  void tell(SharedOrderRow row) {
    final order = _purchase(row);
    if (order == null || _takesNothing(order)) return;
    final sales = demoCustomerOrders(_fixture, DemoSpaceKey.of(row.seller));
    final quote = row.documents[CounterpartKind.quote];
    final sale =
        row.documents[CounterpartKind.salesOrder] ?? (quote == null ? null : sales.orderOfQuote(row.seller, quote)?.id);
    final ships = sale == null ? null : sales.shippingOf(row.seller, sale);
    // an accepted quote ships before it becomes an order; a seller that has only a draft ships nothing yet
    if (ships == null && (sale != null || row.origin != CounterpartKind.quote)) return;
    final lines = _soldLines(row, order);
    _fixture.stores.at(DemoSpaceKey.of(row.buyer)).orders.sellerShips(order.id, ships?.day, {
      for (final MapEntry(:key, :value) in (ships?.days ?? const <String, DateTime>{}).entries)
        ?lines[key]: value,
    });
    final made = demoGoodsDeliveryMade(_fixture.space(DemoSpaceKey.of(row.seller)).money);
    final sources = {?quote, ?sale, ?ships?.invoiceId};
    if (made == null) return;
    for (final (:delivery, :back) in made.shippedOf(sources)) {
      _keep(row, delivery.id, (number) => _said(number, delivery, back, lines), {
        for (final MapEntry(:key, :value) in delivery.again.entries) ?lines[key]: value,
      });
    }
    _settle(row, order, sale == null ? (closed: false, cancelled: false) : sales.standing(row.seller, sale));
  }

  /// The line of [order] each line the seller of [row] sells belongs to, by the seller's line: those of its order, or of what
  /// the two agreed on while there is none.
  Map<String, int> _soldLines(SharedOrderRow row, PurchaseOrder order) {
    final sales = demoCustomerOrders(_fixture, DemoSpaceKey.of(row.seller));
    final quote = row.documents[CounterpartKind.quote];
    final sale =
        row.documents[CounterpartKind.salesOrder] ?? (quote == null ? null : sales.orderOfQuote(row.seller, quote)?.id);
    final ships = sale == null ? null : sales.shippingOf(row.seller, sale);
    return _linesOf(row, ships == null ? row.versions.last.terms.lines : demoSoldLines(ships.lines), order);
  }

  /// Whether [order] is told nothing: it was not ordered yet, or it was cancelled or closed.
  bool _takesNothing(PurchaseOrder order) => switch (order.state) {
    PurchaseOrderState.draft || PurchaseOrderState.cancelled || PurchaseOrderState.closed => true,
    _ => false,
  };

  /// The line of [order] each of the [sold] lines belongs to, by the seller's line. One that is counted in another unit
  /// belongs to none: its quantity would say something else.
  Map<String, int> _linesOf(SharedOrderRow row, List<CounterpartLine> sold, PurchaseOrder order) {
    final sales = demoSharedTerms('', order.currency, sold);
    return {
      for (final (:sale, :purchase) in pairedLines(row.matches, sales, demoPurchaseTerms(order)))
        if (sale != null && purchase != null && {sale.unit, purchase.unit}.difference({''}).length < 2)
          sale.id: int.parse(purchase.id),
    };
  }

  /// Keeps the seller's delivery [id] in [row] as [say] words it under its number: the one it has, else the next one.
  /// [again] is what of its lines is sent again.
  void _keep(SharedOrderRow row, String id, SentDelivery Function(int number) say, Map<int, ExactQuantity> again) {
    final at = row.told.indexOfId(id);
    if (at < 0) {
      row.told.add((id: id, said: say(row.told.length + 1), again: again));
    } else {
      row.told[at] = (id: id, said: say(at + 1), again: again);
    }
  }

  /// [delivery] as the buyer reads it, the lines of its order named by [lines]: what belongs to none is only counted, and
  /// what came [back] is said.
  SentDelivery _said(int number, GoodsDelivery delivery, Map<String, ExactQuantity> back, Map<String, int> lines) {
    final sent = [
      for (final MapEntry(key: line, value: quantity) in delivery.lines.entries)
        if (lines[line] case final no?) (lineNo: no, quantity: quantity, takenBack: back[line] ?? ExactQuantity.zero),
    ]..sort((a, b) => a.lineNo.compareTo(b.lineNo));
    return SentDelivery(
      number: number,
      deliveredOn: delivery.day,
      carrier: delivery.carriage.carrier,
      trackingCode: delivery.carriage.trackingCode,
      leftOut: delivery.lines.length - sent.length,
      takenBack: sent.isNotEmpty && sent.every((l) => l.takenBack >= l.quantity),
      lines: sent,
    );
  }

  @override
  CounterpartShipment? read(SharedOrderRow row) {
    final order = _purchase(row);
    if (order == null) return null;
    final silent = row.told.isEmpty && order.sellerShipsOn == null && order.lines.every((l) => l.sellerShipsOn == null);
    if (silent) return null;
    return CounterpartShipment(
      shipsOn: order.sellerShipsOn,
      lines: [for (final l in order.lines) _lineOf(row, order, l)]..sort((a, b) => a.lineNo.compareTo(b.lineNo)),
      deliveries: [for (final t in row.told) t.said],
    );
  }

  /// What went back of [line] and how much of the refused goods is sent again, as interworkspace_refused_back counts it. Goods
  /// taken back can be booked ones only in a parcel that arrived: none that left after the last booking, as long as the
  /// earlier ones cover what is booked; one back in part when the bookings reach it; one back whole when what is booked
  /// cannot be reached without it, or when as much was refused. Whatever goes again beyond goods never booked was refused.
  _WentBack _wentBack(SharedOrderRow row, PurchaseOrderLine line) {
    final zero = ExactQuantity.zero;
    final booked = line.receivedQuantity + line.rejectedQuantity, known = row.toldAtBooking[line.lineNo] ?? 0;
    final parcels = [
      for (final (i, t) in row.told.indexed)
        for (final l in t.said.lines)
          if (l.lineNo == line.lineNo)
            (quantity: l.quantity, back: l.takenBack, again: t.again[line.lineNo] ?? zero, before: i < known),
    ];
    final early = _sum([for (final p in parcels) if (p.before) p.quantity]);
    final reached = [for (final p in parcels) if (p.before || early < booked) p];
    final sent = _sum([for (final p in reached) p.quantity]);
    var earlier = zero, arrived = zero, refusedBack = zero, again = zero, bookedBack = zero;
    for (final p in reached) {
      final came = p.back < p.quantity ||
          sent - p.quantity < booked ||
          p.quantity <= line.rejectedQuantity && earlier < booked;
      final rest = booked - arrived;
      if (came && rest > zero) {
        refusedBack += p.back;
        again += p.again;
        bookedBack += _above(p.back - _above(p.quantity - rest));
      }
      if (came) arrived += p.quantity;
      earlier += p.quantity;
    }
    final beyond = _sum([for (final p in reached) p.again]) - _above(sent - booked);
    return (refusedBack: refusedBack, refusedAgain: again > beyond ? again : beyond, bookedBack: bookedBack);
  }

  /// The sum of [quantities].
  static ExactQuantity _sum(Iterable<ExactQuantity> quantities) => quantities.fold(ExactQuantity.zero, (a, b) => a + b);

  /// [quantity], or zero where it is below.
  static ExactQuantity _above(ExactQuantity quantity) => quantity.isNegative ? ExactQuantity.zero : quantity;

  /// Opens on the buyer's [order] what the seller sends again for refused goods, never less than already arrived in their
  /// place. An order whose seller cancelled stays as it is.
  void _settle(SharedOrderRow row, PurchaseOrder order, ({bool closed, bool cancelled}) standing) {
    if (standing.cancelled) return;
    _fixture.stores.at(DemoSpaceKey.of(row.buyer)).orders.sellerSendsAgain(order.id, {
      for (final l in order.lines)
        l.lineNo: () {
          final again = _above(_wentBack(row, l).refusedAgain);
          final most = again < l.rejectedQuantity ? again : l.rejectedQuantity;
          final least = _above(l.receivedQuantity + l.rejectedQuantity - l.ordered);
          return most > least ? most : least;
        }(),
    });
  }

  @override
  ({ExactQuantity sent, ExactQuantity accepted})? accepted(SharedOrderRow row, String saleLineId) {
    final order = _purchase(row);
    if (order == null || row.told.isEmpty) return null;
    final no = _soldLines(row, order)[saleLineId];
    final line = order.lines.where((l) => l.lineNo == no).firstOrNull;
    if (line == null) return null;
    final sent = _sum([
      for (final t in row.told)
        for (final l in t.said.lines)
          if (l.lineNo == no) l.quantity,
    ]);
    return (sent: sent, accepted: line.receivedQuantity);
  }

  @override
  bool buyerDone(SharedOrderRow row) =>
      const {PurchaseOrderState.received, PurchaseOrderState.closed}.contains(_purchase(row)?.state);

  /// What was shipped of [line] and did not go back, what of that has not arrived, accepted or rejected, and how much of it
  /// a receipt proposes: no more than the line has left, and nothing once [order] takes no goods.
  ShippedLine _lineOf(SharedOrderRow row, PurchaseOrder order, PurchaseOrderLine line) {
    final zero = ExactQuantity.zero;
    final shipped = [
      for (final t in row.told)
        for (final l in t.said.lines)
          if (l.lineNo == line.lineNo) l.quantity - l.takenBack,
    ].fold(zero, (sum, q) => sum + q);
    final arrived = line.receivedQuantity + line.rejectedQuantity;
    final went = _wentBack(row, line);
    // the goods the seller has back are off once, though both counts name them
    final refused = went.refusedBack < line.rejectedQuantity ? went.refusedBack : line.rejectedQuantity;
    final onTheWay = _above(shipped - arrived + (refused > went.bookedBack ? refused : went.bookedBack));
    final takes = order.state == PurchaseOrderState.sent || order.state == PurchaseOrderState.partlyReceived;
    final settled = line.receivedQuantity + line.refusedForGood;
    final left = takes && line.ordered > settled ? line.ordered - settled : zero;
    return (
      lineNo: line.lineNo,
      shipsOn: line.sellerShipsOn,
      shipped: shipped,
      onTheWay: onTheWay,
      proposed: onTheWay < left ? onTheWay : left,
    );
  }
}
