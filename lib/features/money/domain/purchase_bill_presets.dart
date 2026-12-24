// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a line of a supplier's bill starts at before anybody typed: its VAT rate, the share of it that may be deducted and what
// it was bought for. One place, with the reason beside each answer, so the form can say where a figure comes from.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;

import 'expense_category.dart';
import 'purchase_line.dart';
import 'purchase_order.dart';
import 'purchase_order_proposals.dart';
import 'supplier_billed.dart';

/// Who answered the VAT rate of a line.
enum BillVatSource {
  /// The business is not subject to VAT: its bills have no rate at all.
  businessWithoutVat,

  /// The line of the order the bill charges.
  order,

  /// The supplier's last bill had no VAT.
  supplierWithoutVat,

  /// The item the line buys.
  item,

  /// The supplier's last approved bill for the same purpose.
  lastBill,

  /// The expense category of the bill.
  category,

  /// The standard rate of the business.
  standard,

  /// Nobody: a person has to say it.
  nobody,
}

/// The VAT a line starts at, and who said so.
class BillVatPreset {
  const BillVatPreset(this.source, {this.percent, this.deductiblePct = 100});

  final BillVatSource source;

  /// The rate; 0 is "No VAT", a decision. Null where none is proposed.
  final double? percent;

  /// The percent of the VAT that may be deducted.
  final double deductiblePct;

  /// Whether the line starts at "No VAT".
  bool get isNoVat => percent == 0;
}

/// What the business and the supplier say of the VAT of every line: whether the business charges VAT at all, where the supplier
/// is, and the rates of the business.
typedef BillVatSetting = ({bool businessChargesVat, SupplierPlace place, List<VatRate> rates});

/// The rates an item names: the purchase rate of its group, and its own (empty for the business's default).
typedef ItemVatRates = ({String? groupRateId, String? ownRateId});

/// The VAT of a new bill line for [purpose]: the rate of the first that answers, in the order of [BillVatSource]. The share
/// comes from the supplier's last bill for the same purpose, else from [category], else it is 100 %: an order or an item
/// knows a rate, never what the business may deduct.
///
/// A supplier abroad is proposed nothing from the item, the category or the business's rate, as in the order editor
/// (`proposeVatRate`): only what a person already decided for it answers, on the order or on its last bill.
BillVatPreset proposeBillVat({
  required BillVatSetting setting,
  required PurchasePurpose purpose,
  SupplierBilled billed = SupplierBilled.none,
  PurchaseOrderLine? orderLine,
  ItemVatRates? item,
  ExpenseCategory? category,
}) {
  final (:businessChargesVat, :place, :rates) = setting;
  if (!businessChargesVat) return const BillVatPreset(BillVatSource.businessWithoutVat);
  final last = billed.lastVatFor(purpose);
  final share = last?.deductiblePct ?? category?.deductiblePercent ?? 100;
  BillVatPreset at(BillVatSource source, double percent) => BillVatPreset(source, percent: percent, deductiblePct: share);

  // an order without a rate was saved as "No VAT"
  if (orderLine != null) return at(BillVatSource.order, orderLine.vatRatePercent ?? 0);
  if (billed.lastHadNoVat) return at(BillVatSource.supplierWithoutVat, 0);
  final ofItem = proposeVatRate(rates: rates, place: place, groupRateId: item?.groupRateId, itemRateId: item?.ownRateId);
  if (ofItem != null) return at(BillVatSource.item, ofItem.percent);
  if (last != null) return at(BillVatSource.lastBill, last.percent);
  if (place != SupplierPlace.abroad) {
    if (category?.vatRatePercent case final percent?) return at(BillVatSource.category, percent);
    final standard = rates.where((r) => r.active && r.isDefault).firstOrNull;
    if (standard != null) return at(BillVatSource.standard, standard.percent);
  }
  return BillVatPreset(BillVatSource.nobody, deductiblePct: share);
}

/// What a new bill line is for: goods for resale where its item is one the business sells ([itemIsForResale]), else what the
/// supplier's last bill was for, else day-to-day use.
({PurchasePurpose purpose, bool isService}) proposeBillPurpose({required bool itemIsForResale, SupplierBilled billed = SupplierBilled.none}) {
  if (itemIsForResale) return (purpose: PurchasePurpose.stock, isService: false);
  return billed.lastPurpose ?? (purpose: PurchasePurpose.operating, isService: false);
}
