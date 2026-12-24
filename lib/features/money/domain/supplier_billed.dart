// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the latest approved bills of one supplier say of the next order from it: what an item was last paid, and the VAT the
// supplier charges. Read, never stored: a bill that is corrected changes the answer.
import 'purchase.dart';

/// An approved bill: its day, its currency and its lines.
typedef BilledDocument = ({DateTime day, String currency, List<PurchaseLine> lines});

/// What an item was last bought at: per unit, before VAT.
typedef LastPaid = ({int unitNetCents, String currency, DateTime day});

/// The latest approved bills of one supplier, the newest first.
class SupplierBilled {
  const SupplierBilled(this._bills);

  /// A supplier without an approved bill.
  static const none = SupplierBilled([]);

  final List<BilledDocument> _bills;

  /// What a [unit] of [itemId] was last paid; null where no bill names it, or only in another unit or without its net amount.
  LastPaid? lastPaid(String itemId, String unit) {
    for (final bill in _bills) {
      for (final line in bill.lines) {
        final net = line.netCents;
        if (line.serviceId != itemId || net == null || line.quantity <= 0) continue;
        if (line.unit.isNotEmpty && unit.isNotEmpty && line.unit != unit) continue;
        return (unitNetCents: (net / line.quantity).round(), currency: bill.currency, day: bill.day);
      }
    }
    return null;
  }

  /// The VAT percent [itemId] was last billed under, else the one percent of the last bill; null where that bill has several.
  double? vatPercentOf(String itemId) {
    for (final bill in _bills) {
      for (final line in bill.lines) {
        if (line.serviceId == itemId && line.taxRatePercent != null) return line.taxRatePercent;
      }
    }
    if (_bills.isEmpty) return null;
    final charged = {for (final line in _bills.first.lines) ?line.taxRatePercent};
    return charged.length == 1 ? charged.single : null;
  }
}
