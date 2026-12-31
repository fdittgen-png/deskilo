// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier's bill comes to against the accepted goods of its order, as the server's `purchase_variance` compares
// it: once for putting the bill on hold when it is approved, and again when a credit note is applied to it.
import '../../../settings/setting_defaults.g.dart';
import 'demo_purchase_book.dart';
import 'demo_purchase_rules.dart';
import 'demo_purchases_domain.dart';

/// The order a Demo bill charges: its id, what its accepted goods come to before VAT and, where every price of them has
/// the VAT in it, with VAT, how many of its lines have accepted goods, and its currency.
typedef DemoBillOrder = ({
  String orderId,
  int acceptedCents,
  int? acceptedGrossCents,
  int acceptedLines,
  String currency,
});

/// The comparison of the Demo's bills with the goods their orders accepted.
mixin DemoPurchaseVariance on DemoPurchaseBook {
  /// The Demo's `purchase.variance_tolerance_percent`.
  int varianceTolerancePercent = SettingDefaults.purchaseVarianceTolerancePercent;

  /// The order a bill charges; null for a bill that charges none. The Demo space wires it to its purchase orders.
  DemoBillOrder? Function(String purchaseId)? orderOfBill;

  /// What the bill [d] charges before tax, less the credit notes applied to it.
  int _billedNetCents(PurchaseDetail d) =>
      _less(d, (l) => lineNetCents(netCents: l.netCents, grossCents: l.grossCents, taxCents: l.taxCents));

  /// The same with tax.
  int _billedGrossCents(PurchaseDetail d) => _less(d, (l) => l.grossCents);

  /// How many lines the bill [d] and its credit notes have.
  int _lineCount(PurchaseDetail d) =>
      demoNotesOf(this, d.summary.id).fold(d.lines.length, (sum, note) => sum + note.lines.length);

  /// The sum of [amount] over the lines of the bill [d], less its credit notes.
  int _less(PurchaseDetail d, int Function(PurchaseLine line) amount) {
    int of(PurchaseDetail x) => x.lines.fold(0, (sum, l) => sum + amount(l));
    return demoNotesOf(this, d.summary.id).fold(of(d), (sum, note) => sum - of(note));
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
    bool agrees(int billed, int expected, {int roundingCents = 0}) => !varianceHeld(
      billedNetCents: billed,
      expectedCents: expected,
      tolerancePercent: varianceTolerancePercent,
      sameCurrency: bill.summary.currency.isEmpty || bill.summary.currency == order.currency,
      roundingCents: roundingCents,
    );
    // where every price has the VAT in it, the amount with VAT agrees as well as the one before it; before VAT the two
    // are then apart by the rounding of each line, or the bill has another rate of VAT
    final rounding = order.acceptedLines + _lineCount(bill) + others.fold<int>(0, (sum, d) => sum + _lineCount(d));
    final withVat = switch (order.acceptedGrossCents) {
      final gross? => expectedPayableCents(
        acceptedCents: gross,
        billedBeforeCents: others.fold(0, (sum, d) => sum + _billedGrossCents(d)),
      ),
      null => null,
    };
    return (
      agrees:
          agrees(_billedNetCents(bill), expected) ||
          (withVat != null &&
              agrees(_billedGrossCents(bill), withVat) &&
              agrees(_billedNetCents(bill), expected, roundingCents: rounding)),
      expectedCents: expected,
    );
  }

  /// Puts the payable of the bill [purchaseId], just approved, on hold when it does not agree with its order.
  void holdOnVariance(String purchaseId) {
    final variance = varianceOf(purchaseId);
    final i = supplierRow(purchaseId);
    if (variance == null || variance.agrees || i < 0) return;
    store(i, demoHeld(payables[i].obligation, variance.expectedCents));
  }
}
