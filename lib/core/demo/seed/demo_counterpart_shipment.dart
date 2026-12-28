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
    final lines = _linesOf(row, ships == null ? row.versions.last.terms.lines : demoSoldLines(ships.lines), order);
    _fixture.stores.at(DemoSpaceKey.of(row.buyer)).orders.sellerShips(order.id, ships?.day, {
      for (final MapEntry(:key, :value) in (ships?.days ?? const <String, DateTime>{}).entries)
        ?lines[key]: value,
    });
    final made = demoGoodsDeliveryMade(_fixture.space(DemoSpaceKey.of(row.seller)).money);
    final sources = {?quote, ?sale, ?ships?.invoiceId};
    if (made == null) return;
    for (final (:delivery, :back) in made.shippedOf(sources)) {
      _keep(row, delivery.id, (number) => _said(number, delivery, back, lines));
    }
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
  void _keep(SharedOrderRow row, String id, SentDelivery Function(int number) say) {
    final at = row.told.indexOfId(id);
    if (at < 0) {
      row.told.add((id: id, said: say(row.told.length + 1)));
    } else {
      row.told[at] = (id: id, said: say(at + 1));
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

  /// How much of [line] was refused and is back at the seller: off once, though both counts name it. Goods taken back can be
  /// the refused ones only in a parcel the [booked] goods reach, and a parcel taken back whole only when as much was refused:
  /// else it was called back before it arrived.
  ExactQuantity _refusedBack(SharedOrderRow row, PurchaseOrderLine line, ExactQuantity booked) {
    var earlier = ExactQuantity.zero, back = ExactQuantity.zero;
    for (final t in row.told) {
      final parcel = t.said.lines.where((l) => l.lineNo == line.lineNo);
      for (final l in parcel) {
        final canBeRefused = l.takenBack < l.quantity || l.quantity <= line.rejectedQuantity;
        if (earlier < booked && canBeRefused) back += l.takenBack;
      }
      earlier = parcel.fold(earlier, (sum, l) => sum + l.quantity);
    }
    return back < line.rejectedQuantity ? back : line.rejectedQuantity;
  }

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
    final once = shipped + _refusedBack(row, line, arrived);
    final onTheWay = once > arrived ? once - arrived : zero;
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
