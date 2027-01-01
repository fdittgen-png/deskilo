// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One line of a purchase and what it was bought for.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One line of a document. A null `taxCents` is "the document did not say",
/// never zero; a stated zero is a different, valid value.
/// #2576/#4418 -- what a purchase line is for, decoded once from its
/// `recognition_kind`, in the order the forms offer it.
enum PurchasePurpose {
  operating('operating'),
  stock('stock'),
  asset('asset'),
  prepayment('prepayment'),
  deposit('deposit'),

  /// Nobody classified it yet, or a newer server named a purpose this app
  /// does not know (#3730): it asks for a review and books as an expense.
  unresolved('unresolved');

  const PurchasePurpose(this.wire);

  /// The name the server stores.
  final String wire;

  /// [raw] as this app reads it; a purpose it does not know is [unresolved].
  static PurchasePurpose fromWire(String? raw) {
    for (final p in values) {
      if (p.wire == raw) return p;
    }
    return unresolved;
  }
}

class PurchaseLine {
  const PurchaseLine({
    required this.lineNo,
    required this.description,
    required this.grossCents,
    this.netCents,
    this.taxCents,
    this.taxRatePercent,
    this.recoverableTaxCents,
    this.recognitionKind = 'unresolved',
    this.costSiteId,
    this.resourceKind,
    this.resourceId,
    this.placeName = '',
    this.serviceId,
    this.quantity = 1,
    this.unit = '',
    this.isService = false,
    this.priceOnly = false,
  });

  factory PurchaseLine.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase line');
    return PurchaseLine(
      lineNo: r.integer('line_no'),
      description: r.stringOr('description'),
      grossCents: r.integer('gross_cents'),
      netCents: r.intOrNull('net_cents'),
      taxCents: r.intOrNull('tax_cents'),
      taxRatePercent: r.doubleOrNull('tax_rate_percent'),
      recoverableTaxCents: r.intOrNull('recoverable_tax_cents'),
      recognitionKind: r.stringOr('recognition_kind', 'unresolved'),
      costSiteId: r.stringOrNull('cost_site_id'),
      resourceKind: r.stringOrNull('resource_kind'),
      resourceId: r.stringOrNull('resource_id'),
      placeName: r.stringOr('place_name'),
      serviceId: r.stringOrNull('service_id'),
      quantity: r.doubleOrNull('quantity') ?? 1,
      unit: r.stringOr('unit'),
      isService: r.boolOr('is_service', fallback: false),
      priceOnly: r.boolOr('price_only', fallback: false),
    );
  }

  final int lineNo;
  final String description;
  final int grossCents;
  final int? netCents;
  final int? taxCents;
  final double? taxRatePercent;
  final int? recoverableTaxCents;
  final String recognitionKind;

  /// [recognitionKind] as this app reads it.
  PurchasePurpose get purpose => PurchasePurpose.fromWire(recognitionKind);

  /// #2573 — where the cost belongs: a site of the space, and/or one of its
  /// levels, offices, desks or seats (a resource names its site); null when
  /// the line names none.
  final String? costSiteId;
  final String? resourceKind;
  final String? resourceId;

  /// The name of that place as the server read it; '' when there is none.
  final String placeName;

  /// #3294 — the catalogue item the line bought (a service or a supply of
  /// the space), how many of it and in what unit; null buys no item.
  final String? serviceId;
  final double quantity;
  final String unit;

  /// Whether the line is a bought service, whose tax can be due with the money instead of the bill.
  final bool isService;

  /// Whether the line of a credit note corrects the price of the goods it names: an amount and no pieces, its [quantity] is 0.
  final bool priceOnly;

  bool get taxStated => taxCents != null;

  /// This line with its tax stated: [percent], [taxCents] of its amount and the [deductibleCents] of them.
  PurchaseLine withTax({
    required double percent,
    required int taxCents,
    required int deductibleCents,
    required bool isService,
  }) => PurchaseLine(
    lineNo: lineNo,
    description: description,
    grossCents: grossCents,
    netCents: grossCents - taxCents,
    taxCents: taxCents,
    taxRatePercent: percent,
    recoverableTaxCents: deductibleCents,
    recognitionKind: recognitionKind,
    costSiteId: costSiteId,
    resourceKind: resourceKind,
    resourceId: resourceId,
    placeName: placeName,
    serviceId: serviceId,
    quantity: quantity,
    unit: unit,
    isService: isService,
    priceOnly: priceOnly,
  );
}
