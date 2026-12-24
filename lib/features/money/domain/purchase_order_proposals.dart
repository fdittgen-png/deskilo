// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518, #4521 -- what a purchase order starts from, resolved in ONE pure place. The inputs are what the person typed, the terms of the
// supplier's article for the item of a line (#4521), and what the supplier gave once (#4518: its preferred contact, the days its orders
// take, the currency they are placed in). The precedence is the same everywhere: a typed value, then the article's, then the supplier's,
// then nothing. Each proposal fills only an entry that is still empty (or still the one proposed before), so what was typed stays; an
// order stores what was entered, never a reference to these, so a later change never rewrites one.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;

import 'supplier_item_terms.dart';

/// What a line holds before a proposal: the text of its fields, and whether its price is still the one proposed before.
typedef LineEntry = ({String description, String unit, double? quantity, int? priceCents, bool priceIsProposed});

/// The supplier's price of an item in a currency other than the order's: shown, never applied or converted.
typedef ElsewherePrice = ({int cents, String currency});

/// What to put into the empty entries of a line; null leaves the entry as it is.
class LineProposal {
  const LineProposal({this.description, this.unit, this.quantity, this.priceCents, this.elsewhere, this.leadDays});

  static const none = LineProposal();

  final String? description;
  final String? unit;
  final double? quantity;
  final int? priceCents;

  /// The article's price when it is in another currency than the order's.
  final ElsewherePrice? elsewhere;

  /// The days an order of this article takes: it counts toward the order's expected day whatever the entries hold.
  final int? leadDays;
}

/// The proposal for a line of an order in [orderCurrency] that names an item the supplier sells as [terms]; [supplier] is what the
/// supplier gave once (the currency of a price that names none).
LineProposal proposeLine({
  required LineEntry entry,
  required SupplierItemTerms? terms,
  required String orderCurrency,
  SupplierDefaults? supplier,
}) {
  if (terms == null) return LineProposal.none;
  final price = terms.netPriceCents;
  final currency = _proposalCurrency(article: terms.priceCurrency, supplier: supplier?.orderCurrency, business: orderCurrency);
  final sameCurrency = currency == orderCurrency;
  return LineProposal(
    description: entry.description.trim().isEmpty ? terms.description : null,
    unit: entry.unit.trim().isEmpty ? terms.purchaseUnit : null,
    quantity: entry.quantity == null ? _firstQuantity(terms) : null,
    priceCents: price != null && sameCurrency && (entry.priceCents == null || entry.priceIsProposed) ? price : null,
    elsewhere: price != null && !sameCurrency ? (cents: price, currency: currency) : null,
    leadDays: terms.leadDays,
  );
}

/// Where a supplier is, seen from the business.
enum SupplierPlace {
  /// In the business's own country.
  home,

  /// In another country.
  abroad,

  /// One of the two countries is not stored.
  unknown;

  /// The place of a supplier in country [supplier] for a business in country [business], both as their codes.
  static SupplierPlace of({required String supplier, required String business}) {
    final (s, b) = (supplier.trim().toUpperCase(), business.trim().toUpperCase());
    if (s.isEmpty || b.isEmpty) return unknown;
    return s == b ? home : abroad;
  }
}

/// The VAT rate a line that names an item is proposed, among the active ones of [rates]: the purchase rate of the item's group
/// ([groupRateId]), else the rate the item itself is under ([itemRateId], empty for the business's default) when the supplier is in the
/// business's country, else the one rate of [lastBillPercent], what the supplier's last bill charged. A supplier abroad is proposed
/// nothing: what its line is taxed at is for a person to say.
VatRate? proposeVatRate({
  required List<VatRate> rates,
  required SupplierPlace place,
  required String? groupRateId,
  required String? itemRateId,
  double? lastBillPercent,
}) {
  if (place == SupplierPlace.abroad) return null;
  final active = [for (final r in rates) if (r.active) r];
  VatRate? byId(String id) => active.where((r) => r.id == id).firstOrNull;
  final ofGroup = groupRateId == null ? null : byId(groupRateId);
  if (ofGroup != null) return ofGroup;
  if (place == SupplierPlace.home && itemRateId != null) {
    final own = itemRateId.isEmpty ? active.where((r) => r.isDefault).firstOrNull : byId(itemRateId);
    if (own != null) return own;
  }
  // two rates of the same percent (books and food) are told apart by a person
  final billed = [for (final r in active) if (r.percent == lastBillPercent) r];
  return billed.length == 1 ? billed.single : null;
}

/// Whether a line bought at [priceCents] in [orderCurrency] per [unit] says something the supplier's article does not: there is no
/// article, or its price or its unit is another. [articleUnit] is the unit the article is bought in. An article priced in another
/// currency is never overwritten by an order.
bool differsFromArticle({
  required SupplierItemTerms? terms,
  required String? articleUnit,
  required int priceCents,
  required String unit,
  required String orderCurrency,
}) {
  if (terms == null) return true;
  if (terms.netPriceCents != null && (terms.priceCurrency ?? orderCurrency) != orderCurrency) return false;
  return terms.netPriceCents != priceCents || (articleUnit != null && articleUnit != unit);
}

/// The quantity a new line starts at: the article's minimum raised to its order multiple, else the multiple itself; null where the
/// article states neither.
double? _firstQuantity(SupplierItemTerms terms) {
  final minimum = terms.minOrderQuantity;
  final multiple = terms.orderMultiple;
  if (minimum == null) return multiple;
  if (multiple == null) return minimum;
  final steps = (minimum / multiple - 1e-9).ceil();
  return (steps < 1 ? 1 : steps) * multiple;
}

/// What the supplier gave once.
typedef SupplierDefaults = ({String? email, String? contactName, int? leadDays, String? orderCurrency});

/// What the order holds before a proposal: the typed recipient, the expected day, and whether that day is still the one proposed before.
typedef OrderEntry = ({String recipient, DateTime? expectedOn, bool expectedIsProposed});

/// What to put into the empty entries of the order; null leaves the entry as it is.
class OrderProposal {
  const OrderProposal({this.email, this.contactName, this.expectedOn});

  static const none = OrderProposal();

  final String? email;
  final String? contactName;
  final DateTime? expectedOn;
}

/// The recipient and the expected day of the order. [lineLeads] are the days the articles of its lines take; the longest counts, else the
/// supplier's own lead time. [today] is the business's today.
OrderProposal proposeOrder({
  required OrderEntry entry,
  required SupplierDefaults defaults,
  required Iterable<int?> lineLeads,
  required DateTime today,
}) {
  final fromLines = lineLeads.whereType<int>().fold<int?>(null, (a, b) => a == null || b > a ? b : a);
  final lead = fromLines ?? defaults.leadDays;
  final mayMove = entry.expectedOn == null || entry.expectedIsProposed;
  return OrderProposal(
    email: entry.recipient.trim().isEmpty ? defaults.email : null,
    contactName: entry.recipient.trim().isEmpty && defaults.email != null ? defaults.contactName : null,
    expectedOn: mayMove && lead != null ? _addDays(today, lead) : null,
  );
}

/// The currency a proposal is made in: the article's, else the one the supplier's orders are placed in, else the business's.
String _proposalCurrency({String? article, String? supplier, required String business}) => article ?? supplier ?? business;

/// [day] plus [days] calendar days.
DateTime _addDays(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);
