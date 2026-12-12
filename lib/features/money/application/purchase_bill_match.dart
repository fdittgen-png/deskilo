// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4964 -- reads what the comparison of a supplier bill with its order needs (the order it charges, its deliveries
// and every bill charging it) and compares it by the one rule (purchase_line_match.dart). Before an approval the
// comparison is read again: a bill approved meanwhile against the same goods leaves less to charge, and the person
// approves only what they saw. The server stays the authority (purchase_variance_hold, 1152).
import '../domain/purchase_match.dart';
import '../domain/purchase_order.dart';

/// A bill's comparison and the evidence it links to.
class BillMatchView {
  const BillMatchView({required this.comparison, this.of, this.billId});

  final BillComparison comparison;

  /// The order, its deliveries and its bills; null when the bill charges no order.
  final OrderBills? of;
  final String? billId;

  /// The order's other bills that count or wait: approved, or awaiting approval.
  List<MatchBill> get earlier => [
    for (final b in of?.bills ?? const <MatchBill>[])
      if (b.id != billId && (b.approved || b.pending)) b,
  ];
}

/// The comparison of the bill [billId] in [currency] with the order it charges.
Future<BillMatchView> readBillMatch(
  PurchaseOrderRepository repo, {
  required String workspaceId,
  required String billId,
  required String currency,
  UnitStep? unitStep,
}) async {
  final orderId = await repo.billOrderId(workspaceId, billId);
  final of = orderId == null ? null : await repo.fetchOrderBills(workspaceId, orderId);
  final own = of?.bills.where((b) => b.id == billId).firstOrNull;
  return BillMatchView(
    of: of,
    billId: billId,
    comparison: compareBill(
      of: of,
      billCurrency: currency,
      proposed: own?.lines ?? const [],
      billId: billId,
      unitStep: unitStep,
    ),
  );
}

/// Whether [fresh] leaves the bill less matched than the person saw in [seen]: more unmatched on a line, or more
/// exposure. The approval stops and shows the comparison again instead of approving on the old one.
bool billMatchWorsened(BillComparison seen, BillComparison fresh) {
  if (fresh.exposureCents > seen.exposureCents) return true;
  for (final l in fresh.lines) {
    final was = seen.lines.where((s) => s.line.lineNo == l.line.lineNo).firstOrNull;
    if (l.unmatched > (was?.unmatched ?? l.proposed)) return true;
  }
  return false;
}
