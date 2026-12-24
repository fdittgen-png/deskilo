// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a purchase draft sends to `save_purchase_draft_v1`: its lines, each
// with its tax as the document states it and the place its cost belongs to.
// The server derives the actor, the state and the totals; none is sent.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'purchase.dart';
import 'purchase_bill_amounts.dart';

/// #2573 — a place a purchase line can name: a site of the space, or one of
/// its levels or offices (a resource names its site on the server).
class PurchasePlace {
  const PurchasePlace({
    required this.kind,
    required this.id,
    required this.name,
    this.siteId,
  });

  /// `site`, `level` or `office`.
  final String kind;
  final String id;
  final String name;

  /// The site a level or an office was filed under with it; null where the place names its own.
  final String? siteId;

  /// The kind as a named value; null: one this build does not know.
  PurchasePlaceKind? get placeKind =>
      PurchasePlaceKind.values.asNameMap()[kind];

  bool get isSite => placeKind == PurchasePlaceKind.site;

  /// The keys the line sends for this place.
  Map<String, Object?> toJson() => isSite
      ? {'cost_site_id': id}
      : {'resource_kind': kind, 'resource_id': id, 'cost_site_id': ?siteId};

  @override
  bool operator ==(Object other) =>
      other is PurchasePlace && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// One line of a draft. A null [taxCents] is "the document did not say",
/// never zero.
class PurchaseLineDraft {
  const PurchaseLineDraft({
    required this.grossCents,
    this.description = '',
    this.taxCents,
    this.taxRatePercent,
    this.recoverableTaxCents,
    this.recognitionKind = 'unresolved',
    this.place,
    this.item,
    this.quantity = 1,
    this.unit = '',
    this.isService = false,
  });

  /// The line [l] as a draft holds it, with everything it says: saved again it is the same line.
  factory PurchaseLineDraft.ofLine(PurchaseLine l) => PurchaseLineDraft(
    grossCents: l.grossCents,
    description: l.description,
    taxCents: l.taxCents,
    taxRatePercent: l.taxRatePercent,
    recoverableTaxCents: l.recoverableTaxCents,
    recognitionKind: l.recognitionKind,
    place: switch ((l.resourceKind, l.resourceId, l.costSiteId)) {
      (final kind?, final id?, final site) => PurchasePlace(kind: kind, id: id, name: l.placeName, siteId: site),
      (_, _, final site?) => PurchasePlace(kind: PurchasePlaceKind.site.name, id: site, name: l.placeName),
      _ => null,
    },
    item: l.serviceId == null ? null : PurchaseItem(serviceId: l.serviceId!, quantity: l.quantity, unit: l.unit),
    quantity: l.quantity,
    unit: l.unit,
    isService: l.isService,
  );

  /// A line of [grossCents] taxed at [percent], of which [deductiblePct]
  /// percent of the tax may be deducted, split as the server rounds it
  /// (`vat_split_net`, `vat_input_split`). A [percent] of 0 states a line
  /// without tax ("No VAT": zero-rated or exempt), which is not an unknown
  /// tax.
  factory PurchaseLineDraft.atRate({
    required int grossCents,
    required double percent,
    required double deductiblePct,
    String description = '',
    String recognitionKind = 'unresolved',
    PurchasePlace? place,
  }) {
    final amounts = billLineAmounts(
      grossCents: grossCents,
      percent: percent,
      deductiblePct: deductiblePct,
    );
    return PurchaseLineDraft(
      grossCents: grossCents,
      description: description,
      taxCents: amounts.taxCents,
      taxRatePercent: percent <= 0 ? 0 : percent,
      recoverableTaxCents: amounts.deductibleCents,
      recognitionKind: recognitionKind,
      place: place,
    );
  }

  /// This line with the tax the paper prints, [printed], where its supplier rounds in a way of its own (`billTaxFits`), of which
  /// [deductiblePct] percent may be deducted. A line without VAT stays one.
  PurchaseLineDraft withPrintedTax(int printed, {required double deductiblePct}) {
    final amounts = billLineAmounts(
      grossCents: grossCents,
      percent: taxRatePercent ?? 0,
      deductiblePct: deductiblePct,
      taxCents: printed,
    );
    if (amounts.taxCents == 0) return this;
    return PurchaseLineDraft(
      grossCents: grossCents,
      description: description,
      taxCents: amounts.taxCents,
      taxRatePercent: taxRatePercent,
      recoverableTaxCents: amounts.deductibleCents,
      recognitionKind: recognitionKind,
      place: place,
      item: item,
      quantity: quantity,
      unit: unit,
      isService: isService,
    );
  }

  /// This line charging [quantity] of what it names, in [unit]: of the catalogue [item], or of its own words where that is null.
  PurchaseLineDraft charging({PurchaseItem? item, double quantity = 1, String unit = '', bool isService = false}) => PurchaseLineDraft(
    grossCents: grossCents,
    description: description,
    taxCents: taxCents,
    taxRatePercent: taxRatePercent,
    recoverableTaxCents: recoverableTaxCents,
    recognitionKind: recognitionKind,
    place: place,
    item: item,
    quantity: quantity,
    unit: unit,
    isService: isService,
  );

  final int grossCents;
  final String description;
  final int? taxCents;
  final double? taxRatePercent;

  /// The tax the space may deduct; null while nobody has qualified it.
  final int? recoverableTaxCents;

  /// What the line is for, in the server's words: `operating`, `stock`,
  /// `asset`, `prepayment`, `deposit` or `unresolved` (needs review).
  final String recognitionKind;
  final PurchasePlace? place;

  /// #3294 — the catalogue item the line bought, with its quantity and
  /// unit; null buys no item.
  final PurchaseItem? item;

  /// How many of what the description names, and in what unit, on a line that
  /// buys no item; a line with an [item] says both there.
  final double quantity;
  final String unit;

  /// Whether the line is a bought service, whose tax can be due with the money.
  final bool isService;

  /// How many the line charges, of its item or of its own words.
  double get chargedQuantity => item?.quantity ?? quantity;

  /// The unit it charges them in.
  String get chargedUnit => item?.unit ?? unit;

  Map<String, Object?> toJson() => {
    'description': description,
    'gross_cents': grossCents,
    'recognition_kind': recognitionKind,
    if (taxCents != null) ...{
      'tax_cents': taxCents,
      'net_cents': grossCents - taxCents!,
    },
    'tax_rate_percent': ?taxRatePercent,
    'recoverable_tax_cents': ?recoverableTaxCents,
    ...?place?.toJson(),
    ...?item?.toJson(),
    if (item == null && (quantity != 1 || unit.isNotEmpty)) ...{'quantity': quantity, 'unit': unit},
    if (isService) 'is_service': true,
  };

  /// The line as the server stores it at [lineNo] (the demonstration).
  PurchaseLine toLine(int lineNo) => PurchaseLine(
    lineNo: lineNo,
    description: description,
    grossCents: grossCents,
    netCents: taxCents == null ? null : grossCents - taxCents!,
    taxCents: taxCents,
    taxRatePercent: taxRatePercent,
    recoverableTaxCents: recoverableTaxCents,
    recognitionKind: recognitionKind,
    costSiteId: place?.isSite == true ? place!.id : place?.siteId,
    resourceKind: place?.isSite == false ? place!.kind : null,
    resourceId: place?.isSite == false ? place!.id : null,
    placeName: place?.name ?? '',
    serviceId: item?.serviceId,
    quantity: chargedQuantity,
    unit: chargedUnit,
    isService: isService,
  );
}

/// #3294 — what a purchase line bought: a catalogue item of the space, how
/// many of it (above zero) and in what unit.
class PurchaseItem {
  const PurchaseItem({
    required this.serviceId,
    required this.quantity,
    this.unit = '',
  });

  final String serviceId;
  final double quantity;
  final String unit;

  Map<String, Object?> toJson() => {
    'service_id': serviceId,
    'quantity': quantity,
    'unit': unit,
  };

  @override
  bool operator ==(Object other) =>
      other is PurchaseItem &&
      other.serviceId == serviceId &&
      other.quantity == quantity &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(serviceId, quantity, unit);
}

/// A draft `save_purchase_draft_v1` takes.
abstract interface class PurchaseDraft {
  /// Null for a new document.
  String? get purchaseId;
  int get expectedRevision;
  PurchaseKind get kind;
  String get category;
  String get reference;
  DateTime? get originalDate;
  DateTime? get dueOn;
  List<PurchaseLineDraft> get lines;

  /// The RPC's payload.
  Map<String, Object?> toPayload();
}

String? _day(DateTime? d) => d == null ? null : isoDay(d);

/// A supplier's bill as the form keeps it. [PurchaseBillDraft.withLines] holds the lines of the paper;
/// the unnamed constructor makes the one line, its tax optional, of the callers that know no more.
class PurchaseBillDraft implements PurchaseDraft {
  const PurchaseBillDraft({
    required this.grossCents,
    this.purchaseId,
    this.expectedRevision = 0,
    this.supplierId,
    this.reference = '',
    this.description = '',
    this.originalDate,
    this.dueOn,
    this.taxCents,
    this.recognitionKind = 'unresolved',
    this.place,
    this.currency,
    this.exchangeRate,
    this.item,
    this.sourceBankLineId,
    this.categoryId,
  }) : _lines = null;

  /// A bill of [lines], each with its own rate, deductible share, purpose and place.
  PurchaseBillDraft.withLines({
    required List<PurchaseLineDraft> lines,
    this.purchaseId,
    this.expectedRevision = 0,
    this.supplierId,
    this.reference = '',
    this.originalDate,
    this.dueOn,
    this.currency,
    this.exchangeRate,
    this.sourceBankLineId,
    this.categoryId,
  }) : _lines = List.unmodifiable(lines),
       grossCents = lines.fold(0, (sum, l) => sum + l.grossCents),
       description = '',
       taxCents = null,
       recognitionKind = PurchasePurpose.unresolved.wire,
       place = null,
       item = null;

  /// The draft bill [d] as it was saved, ready to be changed and saved over its revision. [businessCurrency] is what a bill
  /// without a currency of its own is in; [exchangeRate] the rate recorded with one that has. What the form does not hold (the bank
  /// line, the order, the evidence, who paid) is not sent, and the server keeps it.
  factory PurchaseBillDraft.ofDetail(PurchaseDetail d, {required String businessCurrency, ExchangeRateEntry? exchangeRate}) {
    final currency = d.summary.currency.toUpperCase();
    return PurchaseBillDraft.withLines(
      lines: [for (final l in d.lines) PurchaseLineDraft.ofLine(l)],
      purchaseId: d.summary.id,
      expectedRevision: d.revision,
      supplierId: d.summary.supplierId,
      reference: d.summary.reference,
      originalDate: d.summary.originalDate,
      dueOn: d.dueOn,
      currency: currency.isEmpty || currency == businessCurrency.toUpperCase() ? null : currency,
      exchangeRate: exchangeRate,
      categoryId: d.summary.categoryId,
    );
  }

  /// The lines of the paper; null where the one line is made of the fields below.
  final List<PurchaseLineDraft>? _lines;

  @override
  final String? purchaseId;
  @override
  final int expectedRevision;
  final String? supplierId;

  /// #5201 -- the bank debit a new bill is recorded from; null for none.
  final String? sourceBankLineId;

  /// #5201 -- the expense category the bill is filed under; null for none.
  final String? categoryId;
  @override
  final String reference;
  final String description;
  @override
  final DateTime? originalDate;
  @override
  final DateTime? dueOn;
  final int grossCents;

  /// The tax the bill states; null when it does not (partial, not zero).
  final int? taxCents;

  /// #2576 — what the line is for, in the server's words: `operating`,
  /// `stock`, `asset`, `prepayment`, `deposit` or `unresolved` (needs
  /// review). Nobody has to choose a tax class or a useful life to submit.
  final String recognitionKind;

  /// #2573 — where its cost belongs; null names no place.
  final PurchasePlace? place;

  /// The bill's currency when it is not the space's; null is the space's.
  final String? currency;

  /// The rate recorded with a bill in another currency.
  final ExchangeRateEntry? exchangeRate;

  /// #3294 — the catalogue item the bill's line bought; null buys none.
  final PurchaseItem? item;

  @override
  PurchaseKind get kind => PurchaseKind.bill;

  @override
  String get category => '';

  @override
  List<PurchaseLineDraft> get lines => _lines ?? [
    PurchaseLineDraft(
      grossCents: grossCents,
      description: description,
      taxCents: taxCents,
      recognitionKind: recognitionKind,
      place: place,
      item: item,
    ),
  ];

  @override
  Map<String, Object?> toPayload() => {
    if (purchaseId != null) 'purchase_id': purchaseId,
    'kind': PurchaseKind.bill.wire,
    'supplier_id': supplierId,
    'original_reference': reference,
    'original_date': _day(originalDate),
    'due_on': _day(dueOn),
    'lines': [for (final l in lines) l.toJson()],
    'currency': ?currency,
    'exchange_rate': ?exchangeRate?.toJson(),
    'source_bank_line_id': ?sourceBankLineId,
    'category_id': ?categoryId,
  };
}

/// #2573 — a member's receipt of several lines: each line its own rate,
/// deductible share, class and place. Submitted, it files ONE expense of the
/// whole amount through the existing validation.
class PurchaseReceiptDraft implements PurchaseDraft {
  const PurchaseReceiptDraft({
    required this.category,
    required this.lines,
    this.purchaseId,
    this.expectedRevision = 0,
    this.reference = '',
    this.originalDate,
  });

  @override
  final String? purchaseId;
  @override
  final int expectedRevision;
  @override
  final String category;
  @override
  final List<PurchaseLineDraft> lines;
  @override
  final String reference;
  @override
  final DateTime? originalDate;

  @override
  DateTime? get dueOn => null;

  @override
  PurchaseKind get kind => PurchaseKind.memberReceipt;

  int get grossCents => lines.fold(0, (sum, l) => sum + l.grossCents);

  /// The same entries under the next revision of [purchaseId].
  PurchaseReceiptDraft savedAs(String purchaseId, int expectedRevision) =>
      PurchaseReceiptDraft(
        category: category,
        lines: lines,
        purchaseId: purchaseId,
        expectedRevision: expectedRevision,
        reference: reference,
        originalDate: originalDate,
      );

  @override
  Map<String, Object?> toPayload() => {
    if (purchaseId != null) 'purchase_id': purchaseId,
    'kind': PurchaseKind.memberReceipt.wire,
    'category': category,
    'original_reference': reference,
    'original_date': _day(originalDate),
    'lines': [for (final l in lines) l.toJson()],
  };
}

/// Why a receipt cannot be sent yet.
enum ReceiptProblem { amount, deductible }

/// The first problem of a receipt whose lines were typed as [grosses]
/// (null: not a number) and [shares] (null: not a number), with the index
/// of its line; null when it can be sent. The server checks again.
({ReceiptProblem problem, int line})? receiptProblem({
  required List<int?> grosses,
  required List<double?> shares,
}) {
  for (var i = 0; i < grosses.length; i++) {
    final g = grosses[i];
    if (g == null || g <= 0) return (problem: ReceiptProblem.amount, line: i);
  }
  for (var i = 0; i < shares.length; i++) {
    final s = shares[i];
    if (s == null || s < 0 || s > 100) {
      return (problem: ReceiptProblem.deductible, line: i);
    }
  }
  return null;
}

/// #4418 -- what a purchase line's place is.
enum PurchasePlaceKind { site, level, office }
