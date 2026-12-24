// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier's bill comes to against the accepted goods of its order, as the server's `purchase_variance` compares
// it: once for putting the bill on hold when it is approved, and again when a credit note is applied to it.
import '../../../settings/setting_defaults.g.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchases_domain.dart';

/// The order a Demo bill charges: its id, what its accepted goods come to, and its currency.
typedef DemoBillOrder = ({String orderId, int acceptedCents, String currency});

/// The comparison of the Demo's bills with the goods their orders accepted.
mixin DemoPurchaseVariance on DemoPurchaseBook {
  /// The Demo's `purchase.variance_tolerance_percent`.
  int varianceTolerancePercent = SettingDefaults.purchaseVarianceTolerancePercent;

  /// The order a bill charges; null for a bill that charges none. The Demo space wires it to its purchase orders.
  DemoBillOrder? Function(String purchaseId)? orderOfBill;

  /// What the bill [d] charges before tax, less the credit notes applied to it.
  int _billedNetCents(PurchaseDetail d) {
    int netOf(PurchaseDetail x) => x.lines.fold(
      0,
      (sum, l) => sum + lineNetCents(netCents: l.netCents, grossCents: l.grossCents, taxCents: l.taxCents),
    );
    return demoNotesOf(this, d.summary.id).fold(netOf(d), (sum, note) => sum - netOf(note));
  }

  /// Whether the bill [purchaseId] agrees with the accepted goods of its order, and what those goods leave to charge
  /// once the order's other approved bills are counted; null for a bill without an order.
  ({bool agrees, int expectedCents})? varianceOf(String purchaseId) {
    final order = orderOfBill?.call(purchaseId);
    final i = doc(purchaseId);
    if (order == null || i < 0) return null;
    final others = held.where(
      (d) =>
          d.summary.id != purchaseId &&
          d.summary.kind == PurchaseKind.bill &&
          d.summary.state == PurchaseState.approved &&
          orderOfBill?.call(d.summary.id)?.orderId == order.orderId,
    );
    final expected = expectedPayableCents(
      acceptedCents: order.acceptedCents,
      billedBeforeCents: others.fold(0, (sum, d) => sum + _billedNetCents(d)),
    );
    final bill = held[i];
    return (
      agrees: !varianceHeld(
        billedNetCents: _billedNetCents(bill),
        expectedCents: expected,
        tolerancePercent: varianceTolerancePercent,
        sameCurrency: bill.summary.currency.isEmpty || bill.summary.currency == order.currency,
      ),
      expectedCents: expected,
    );
  }

  /// Puts the payable of the bill [purchaseId], just approved, on hold when it does not agree with its order.
  void holdOnVariance(String purchaseId) {
    final variance = varianceOf(purchaseId);
    final i = payables.indexWhere((r) => r.purchase.id == purchaseId);
    if (variance == null || variance.agrees || i < 0) return;
    store(i, demoHeld(payables[i].obligation, variance.expectedCents));
  }
}
