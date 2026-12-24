// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the latest approved bills of one supplier say of the next order from it: what an item was last paid, and the VAT the
// supplier charges; and of its next bill: the VAT, the share of it and the purpose its lines had. Read, never stored: a bill that is corrected changes the answer.
import 'purchase.dart';
import 'purchase_bill_amounts.dart';

/// An approved bill: its day, its currency and its lines.
typedef BilledDocument = ({DateTime day, String currency, List<PurchaseLine> lines});

/// What an item was last bought at: per unit, before VAT.
typedef LastPaid = ({int unitNetCents, String currency, DateTime day});

/// The VAT a supplier's bill had: its percent (0 is "No VAT"), and the percent of it that was deducted, null where nobody said.
typedef BilledVat = ({double percent, double? deductiblePct});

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

  /// Whether the last bill said of every line that it has no VAT. A bill whose tax nobody stated says nothing.
  bool get lastHadNoVat => _bills.isNotEmpty && _bills.first.lines.isNotEmpty && _bills.first.lines.every((l) => l.taxCents == 0);

  /// The VAT of the last bill with a line for [purpose]; null where no bill has one, or that bill has several rates for it:
  /// which of them the next one has is for a person to say.
  BilledVat? lastVatFor(PurchasePurpose purpose) {
    for (final bill in _bills) {
      final found = {
        for (final l in bill.lines)
          if (l.purpose == purpose)
            if (_percentOf(l) case final percent?)
              (percent: percent, deductiblePct: deductibleShareOf(taxCents: l.taxCents, deductibleCents: l.recoverableTaxCents)),
      };
      if (found.isEmpty) continue;
      final percents = {for (final v in found) v.percent};
      if (percents.length > 1) return null;
      return found.length == 1 ? found.single : (percent: percents.single, deductiblePct: null);
    }
    return null;
  }

  /// What the last bill was for, by its first line that says so and is no goods for resale; null where none says it.
  ({PurchasePurpose purpose, bool isService})? get lastPurpose {
    for (final bill in _bills) {
      for (final l in bill.lines) {
        if (l.purpose == PurchasePurpose.unresolved || l.purpose == PurchasePurpose.stock) continue;
        return (purpose: l.purpose, isService: l.isService);
      }
    }
    return null;
  }

  /// The percent [l] was taxed at, 0 for a line stated without tax; null where nobody stated it.
  static double? _percentOf(PurchaseLine l) => l.taxCents == 0 ? 0 : l.taxRatePercent;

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
