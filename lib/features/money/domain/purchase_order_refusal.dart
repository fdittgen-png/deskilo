// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server names when it refuses a purchase order: a field of the order or of one of its lines, and why.

/// A field of a purchase order or of its line, as `save_purchase_order_v1` names it.
enum PurchaseOrderRefusedField {
  supplier('supplier_id'),
  email('recipient_email'),
  project('project_id'),
  order('order_id'),
  item('service_id'),
  variant('variant_id'),
  description('description'),
  quantity('quantity'),
  price('unit_price_cents'),

  /// Whether the VAT is in the price.
  priceGross('price_gross'),
  unit('unit'),
  vatRate('vat_rate_id'),
  vatPercent('vat_rate_percent'),

  /// No field, or one the form does not have.
  unknown('');

  const PurchaseOrderRefusedField(this.wire);
  final String wire;

  /// The field the server calls [wire].
  static PurchaseOrderRefusedField of(String? wire) => values.firstWhere((f) => f.wire == wire, orElse: () => unknown);
}

/// Why a field or the order was refused, where that decides what is said.
enum PurchaseOrderRefusalReason {
  closed('closed'),
  projectBook('project_book'),
  notDraft('not_draft'),

  /// What the field names is not there.
  missing('unknown'),

  /// Every reason this app has no words of its own for.
  unknown('');

  const PurchaseOrderRefusalReason(this.wire);
  final String wire;

  /// The reason the server calls [wire].
  static PurchaseOrderRefusalReason of(String? wire) => values.firstWhere((r) => r.wire == wire, orElse: () => unknown);
}
