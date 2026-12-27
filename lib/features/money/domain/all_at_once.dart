// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether everything of an accepted quote or a confirmed order can be handed over now, so that one press may make what is
// missing of order, delivery and invoice: worked out from what the server says, never guessed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:meta/meta.dart';

import 'customer_order.dart';
import 'customer_quote.dart';

/// What lies of one item at the place goods leave from, in the unit the stock counts it in.
typedef PlaceStock = ({String itemId, String? variantId, ExactQuantity quantity, String unit});

/// What the one press would take out of the stock and invoice.
@immutable
class AllAtOnce {
  const AllAtOnce._({required this.goods, required this.totals});

  /// The goods lines that would leave, each with what is left of it.
  final List<({StandaloneLine line, ExactQuantity left})> goods;

  /// The amounts the document is said with, which the invoice has to meet.
  final QuoteTotals totals;

  /// The items whose stock decides whether the goods can leave.
  Set<String> get itemIds => {for (final g in goods) g.line.itemId!};

  /// Whether [stock] holds everything that would leave. Lines of one item are asked together. A line in another unit than
  /// the stock counts in is not converted here: it can then not be said that there is enough.
  bool coveredBy(Iterable<PlaceStock> stock) {
    final asked = <(String, String?), ExactQuantity>{};
    for (final (:line, :left) in goods) {
      final item = (line.itemId!, line.variantId);
      if (stock.any((s) => (s.itemId, s.variantId) == item && s.unit != line.unitCode)) return false;
      asked[item] = (asked[item] ?? ExactQuantity.zero) + left;
    }
    return asked.entries.every((want) {
      final there = stock
          .where((s) => (s.itemId, s.variantId) == want.key)
          .fold(ExactQuantity.zero, (sum, s) => sum + s.quantity);
      return !(want.value > there);
    });
  }
}

/// What one press would make of [quote]; null when it needs the single steps: it is not accepted, had an order or
/// [delivered] goods already, or its goods cannot all leave [today] on one delivery.
AllAtOnce? allAtOnceOfQuote(CustomerQuote quote, {required bool delivered, required DateTime today}) {
  final accepted = quote.current;
  if (quote.status != QuoteStatus.accepted || quote.draft != null || accepted == null) return null;
  // a cancelled order stays the quote's one order: the server answers it instead of making another
  if (quote.order != null || quote.invoiceId != null || delivered) return null;
  return _allAtOnce(
    accepted.lines,
    {for (final line in goodsLinesOfQuote(accepted.lines)) line.lineId: line.quantity},
    handover: accepted.header.handover,
    totals: accepted.totals,
    // a sent quote does not say the day of a single line: the run looks at the order it makes before it confirms it
    wantedOn: (line) => line.requestedOn ?? accepted.header.requestedOn,
    today: today,
  );
}

/// What one press would make of [order]; null when it needs the single steps: it is not confirmed, takes goods back, has
/// an advance, a change that is still open, or nothing left to deliver, or its goods cannot all leave [today] on one
/// delivery.
AllAtOnce? allAtOnceOfOrder(CustomerOrder order, {required DateTime today}) {
  final inForce = order.current;
  final delivery = order.delivery;
  final paid = order.payment;
  if (order.status != OrderStatus.confirmed || inForce == null || order.draft != null) return null;
  if (order.invoice != null || order.closed != null || order.hasOpenChange || !order.movesGoods) return null;
  if (paid.advanceMinor != 0 || paid.advancePendingMinor != 0 || paid.advances.isNotEmpty) return null;
  // money that became a deposit invoice is no advance any more, and still needs the single steps
  if (paid.deposits?.standing.isNotEmpty ?? false) return null;
  if (delivery == null || delivery.state == OrderDeliveryState.unknown) return null;
  return _allAtOnce(
    inForce.lines,
    {for (final line in delivery.lines) if (!line.left.isZero) line.lineId: line.left},
    handover: inForce.header.handover,
    totals: inForce.totals,
    wantedOn: (line) => inForce.lineDates[line.lineId]?.requestedOn ?? line.requestedOn ?? inForce.requestedOn,
    today: today,
  );
}

/// Whether [day] is after [today]; no day is none.
bool wantedLater(DateTime? day, DateTime today) => day != null && day.isAfter(today);

/// The plan for what is [left] of [lines]: null unless every goods line left is known with its item, none is wanted after
/// [today] and all go to one address.
AllAtOnce? _allAtOnce(
  List<StandaloneLine> lines,
  Map<String, ExactQuantity> left, {
  required DocumentHandover handover,
  required QuoteTotals? totals,
  required DateTime? Function(StandaloneLine) wantedOn,
  required DateTime today,
}) {
  final goods = [
    for (final line in lines)
      if (left[line.lineId] case final open? when line.suppliesGoods) (line: line, left: open),
  ];
  // a goods line without its identity is not among them, and could not be delivered
  final counted = lines.where((l) => l.suppliesGoods && l.lineId == null).isEmpty && goods.length == left.length;
  if (totals == null || goods.isEmpty || !counted) return null;
  if (goods.any((g) => g.line.itemId == null || wantedLater(wantedOn(g.line), today))) return null;
  final to = lineDestinations(handover, lines);
  if ({for (final g in goods) to[g.line.lineId]?.place}.length > 1) return null;
  return AllAtOnce._(goods: goods, totals: totals);
}
