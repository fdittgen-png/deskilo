// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- a standalone customer invoice as the composer holds it: the
// facts a person enters (a customer, explicit dates and itemised lines) and
// what the server answers (a saved revision, a preview, an issued invoice).
// Nothing here computes an amount or a rate: the server does, and the
// preview is its own answer.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'credit_note_check.dart';
import 'document_handover.dart';
import 'line_price.dart';
import 'previewed_document.dart';
import 'sales_policy.dart';

export 'credit_note_check.dart';
export 'line_price.dart';

/// One itemised line as entered. Quantities and prices stay decimal TEXT:
/// the server reads them exactly and refuses what it cannot keep.
class StandaloneLine {
  const StandaloneLine({
    required this.description,
    required this.quantity,
    required this.unitCode,
    required this.unitLabel,
    required this.unitPrice,
    this.lineId,
    this.unEceCode = '',
    this.grossPrice = false,
    this.baseQuantity = '1',
    this.supply = 'general',
    this.vatRateId,
    this.itemId,
    this.pieceTags = const [],
    this.serviceId,
    this.variantId,
    this.lineNo,
    this.requestedOn,
    this.price,
    this.policies = const SalesPolicies(),
    this.deliveryAddress,
  });

  /// The line's own identity, kept across saves; null until the server gave it.
  final String? lineId;
  final String description;
  final String quantity;
  final String unitCode;
  final String unitLabel;
  final String unEceCode;
  final String unitPrice;

  /// Whether [unitPrice] includes the tax.
  final bool grossPrice;
  final String baseQuantity;

  /// `general` or `property`: what the line supplies, for the place of supply; `goods` for a line that sells a
  /// stock item ([itemId], #4433).
  final String supply;

  /// One of the business's own VAT rates; null takes its default (for goods, the item's own rate first).
  final String? vatRateId;

  /// #4433 -- the stock item a goods line sells; null for a service or property line.
  final String? itemId;

  /// #4433 -- the tags of the pieces a goods line sells, for an item tracked piece by piece; empty otherwise.
  final List<String> pieceTags;

  /// #4510 -- the catalogue service the line was picked from; null for an ad-hoc line. The line's price, rate and supply are
  /// what was agreed and stay as saved: the catalogue only fills the line in.
  final String? serviceId;

  /// #4544 -- the variant of [itemId] the line sells; null for an item that has none and for a line that sells no goods.
  final String? variantId;

  /// #4996 -- the line number of a quotation or a sales order line, the digit string as typed or given (`0010`, `007`);
  /// null on an invoice line and on a line not numbered yet (`line_numbering.dart`).
  final String? lineNo;

  /// The day the customer wants this line by, on a quotation or an order line; null: none of its own. The server
  /// replaces it by the document's own day when that is set.
  final DateTime? requestedOn;

  /// Where [unitPrice] comes from, on a quotation or an order line; null on an invoice line and from a server that does
  /// not say.
  final LinePrice? price;

  /// Whether a part of the line may be delivered, on a quotation or an order line; nothing said: the order's word.
  final SalesPolicies policies;

  /// Where the line's goods go, on a quotation or an order line; null: where the document's go.
  final HandoverAddress? deliveryAddress;

  /// Whether the line supplies goods, from the stock or not: its way of changing hands is asked for.
  bool get suppliesGoods => supply == 'goods';

  /// Whether the line sells goods from the stock.
  bool get isGoods => itemId != null;

  /// The same line with only [description], [quantity], [unit] (code, label and UN/ECE code together), [unitPrice],
  /// [grossPrice] or [vatRateId] changed: the base quantity it was read with, the supply kind and the goods it sells are
  /// kept ([withGoods] changes those).
  StandaloneLine copyWith({
    String? description,
    String? quantity,
    ({String code, String label, String un})? unit,
    String? unitPrice,
    bool? grossPrice,
    String? Function()? vatRateId,
  }) => _copy((c) {
    c
      ..description = description ?? c.description
      ..quantity = quantity ?? c.quantity
      ..unit = unit ?? c.unit
      ..unitPrice = unitPrice ?? c.unitPrice
      ..grossPrice = grossPrice ?? c.grossPrice;
    if (vatRateId != null) c.vatRateId = vatRateId();
  });

  /// The same line with what [change] sets in it; every other fact is kept.
  StandaloneLine _copy(void Function(_LineCopy c) change) {
    final copy = _LineCopy(this);
    change(copy);
    return copy.line;
  }

  /// The same line selling [goods] (the item, or none, and the piece tags): the supply kind follows the item, and a line
  /// given back to the free text drops its pieces.
  StandaloneLine withGoods(({String? itemId, List<String> tags}) goods) => _copy(
    (c) => c
      ..supply = goods.itemId != null ? 'goods' : (supply == 'goods' ? 'general' : supply)
      ..itemId = goods.itemId
      ..pieceTags = goods.itemId == null ? const [] : goods.tags
      ..serviceId = goods.itemId == null ? serviceId : null
      ..variantId = goods.itemId == null || goods.itemId != itemId ? null : variantId,
  );

  /// #4544 -- the same line selling [variant] of its item (null: none).
  StandaloneLine withVariant(String? variant) => _copy((c) => c.variantId = itemId == null ? null : variant);

  /// #4817 -- the quantity as a number (the canonical dot-decimal the line keeps); null while it is not one yet.
  num? get quantityValue => num.tryParse(quantity);

  /// #4817 -- the unit price in [currency]'s minor units (the canonical "100" or "100.5" the line keeps); null while it
  /// is not one, or carries more decimals than [currency] allows (#4938: JPY none, BHD three).
  int? unitPriceMinorIn(String currency) => textToMinor(unitPrice, currency);

  /// The line as a save sends it. The day it is wanted by is not in it: only a quotation's and an order's save send it
  /// ([toDatedWire]), an invoice line has none.
  Map<String, Object?> toWire() => {
    if (lineId != null) 'line_id': lineId,
    'description': description,
    'quantity': quantity,
    'unit': {'code': unitCode, 'label': unitLabel, 'un_ece_code': unEceCode},
    'unit_price': unitPrice,
    'basis': grossPrice ? 'gross' : 'net',
    'base_quantity': baseQuantity,
    'supply': supply,
    if (vatRateId != null) 'vat_rate_id': vatRateId,
    if (itemId != null) 'item_id': itemId,
    if (itemId != null && variantId != null) 'variant_id': variantId,
    if (serviceId != null) 'service_id': serviceId,
    if (pieceTags.isNotEmpty) 'units': [for (final t in pieceTags) {'tag': t}],
    if (lineNo != null) 'line_no': lineNo,
  };

  /// The line as a quotation's or an order's save sends it: with the day it is wanted by, said as none when it has
  /// none, so a day cleared in the editor is cleared on the server too (a line that sends no key keeps its stored day),
  /// with its policies and its own delivery address, said as none in the same way, and with where its price comes from, when that is known: the server
  /// keeps a price sent as typed and works any other out again.
  Map<String, Object?> toDatedWire() => {
    ...toWire(),
    'requested_on': switch (requestedOn) {
      final day? => isoDay(day),
      null => null,
    },
    SalesPolicies.key: policies.toWire(),
    DocumentHandover.addressFact: deliveryAddress?.toWire(),
    if (price case final p?) 'price_source': p.source.wire,
  };

  /// The same line picked from the catalogue service [id] (or from none): a service line supplies [supply], `property` or `general`.
  StandaloneLine withService(String? id, {String? supply}) => _copy(
    (c) => c
      ..supply = id == null || isGoods ? c.supply : supply ?? c.supply
      ..serviceId = isGoods ? null : id,
  );

  /// The same line wanted by [day] (null: no day of its own).
  StandaloneLine withRequestedOn(DateTime? day) => _copy((c) => c.requestedOn = day);

  /// #4996 -- the same line under the line number [number] (null: none).
  StandaloneLine withLineNo(String? number) => _copy((c) => c.lineNo = number);

  /// The same line under the identity [id] the server gave it.
  StandaloneLine withLineId(String? id) => _copy((c) => c.lineId = id);

  /// The same line with where its price comes from (null: not said).
  StandaloneLine withPrice(LinePrice? price) => _copy((c) => c.price = price);

  /// The same line with [policies] as its own word on being delivered in parts.
  StandaloneLine withPolicies(SalesPolicies policies) => _copy((c) => c.policies = policies);

  /// The same line with its goods going to [address] (null: where the document's go).
  StandaloneLine withDeliveryAddress(HandoverAddress? address) => _copy((c) => c.deliveryAddress = address);

  factory StandaloneLine.fromJson(JsonReader r) {
    final u = r.objectOrNull('unit');
    return StandaloneLine(
      lineId: r.stringOrNull('line_id'),
      description: r.stringOr('description'),
      quantity: r.stringOr('quantity'),
      unitCode: u?.stringOr('code') ?? '',
      unitLabel: u?.stringOr('label') ?? '',
      unEceCode: u?.stringOr('un_ece_code') ?? '',
      unitPrice: r.stringOr('unit_price'),
      grossPrice: r.stringOr('basis') == 'gross',
      baseQuantity: r.stringOr('base_quantity', '1'),
      supply: r.stringOr('supply', 'general'),
      vatRateId: r.stringOrNull('vat_rate_id'),
      itemId: r.stringOrNull('item_id'),
      variantId: r.stringOrNull('variant_id'),
      serviceId: r.stringOrNull('service_id'),
      lineNo: r.stringOrNull('line_no'),
      requestedOn: switch (r.stringOrNull('requested_on')) {
        final day? => DateTime.tryParse(day),
        null => null,
      },
      policies: SalesPolicies.fromJson(r.raw(SalesPolicies.key)),
      deliveryAddress: HandoverAddress.ofLine(r.raw(DocumentHandover.addressFact)),
      pieceTags: [
        for (final u in r.objects('units', (u) => u.stringOr('tag')))
          if (u.isNotEmpty) u,
      ],
    );
  }
}

/// A line being copied: every fact of the line it starts from, any of which may be set before [line] is read. One place
/// names all the facts, so a fact added to a line is not lost by one of its copies.
class _LineCopy {
  _LineCopy(this._from)
    : lineId = _from.lineId,
      description = _from.description,
      quantity = _from.quantity,
      unit = (code: _from.unitCode, label: _from.unitLabel, un: _from.unEceCode),
      unitPrice = _from.unitPrice,
      grossPrice = _from.grossPrice,
      supply = _from.supply,
      vatRateId = _from.vatRateId,
      itemId = _from.itemId,
      pieceTags = _from.pieceTags,
      serviceId = _from.serviceId,
      variantId = _from.variantId,
      lineNo = _from.lineNo,
      requestedOn = _from.requestedOn,
      price = _from.price,
      policies = _from.policies,
      deliveryAddress = _from.deliveryAddress;

  final StandaloneLine _from;
  String? lineId;
  String description;
  String quantity;
  ({String code, String label, String un}) unit;
  String unitPrice;
  bool grossPrice;
  String supply;
  String? vatRateId;
  String? itemId;
  List<String> pieceTags;
  String? serviceId;
  String? variantId;
  String? lineNo;
  DateTime? requestedOn;
  LinePrice? price;
  SalesPolicies policies;
  HandoverAddress? deliveryAddress;

  /// The line as set.
  StandaloneLine get line => StandaloneLine(
    lineId: lineId,
    description: description,
    quantity: quantity,
    unitCode: unit.code,
    unitLabel: unit.label,
    unEceCode: unit.un,
    unitPrice: unitPrice,
    grossPrice: grossPrice,
    baseQuantity: _from.baseQuantity,
    supply: supply,
    vatRateId: vatRateId,
    itemId: itemId,
    pieceTags: pieceTags,
    serviceId: serviceId,
    variantId: variantId,
    lineNo: lineNo,
    requestedOn: requestedOn,
    price: price,
    policies: policies,
    deliveryAddress: deliveryAddress,
  );
}

/// #4712 -- the payment terms a quote or a standalone invoice names: a payment-term profile of the business, or none (the
/// customer's own profile, else the business's default). A draft carries one only while the business keeps profiles.
class DocumentTerms {
  const DocumentTerms(this.profileId);

  /// The profile named; null: the customer's.
  final String? profileId;
}

/// The draft as the composer edits it.
class StandaloneDraft {
  const StandaloneDraft({
    required this.subjectMemberId,
    required this.serviceDate,
    required this.dueOn,
    required this.lines,
    this.draftId,
    this.revision,
    this.buyerReference = '',
    this.purchaseOrder = '',
    this.terms,
    this.paymentMethod = '',
  });

  /// Null until the first save; with [revision], the saved state this edits.
  final String? draftId;
  final int? revision;

  /// The customer: a member of the business, the financial subject.
  final String subjectMemberId;
  final DateTime serviceDate;
  final DateTime dueOn;
  final String buyerReference;
  final String purchaseOrder;
  final List<StandaloneLine> lines;

  /// The terms the invoice names; null while the business keeps no profiles (nothing is sent).
  final DocumentTerms? terms;

  /// How the order behind the draft will be paid, a word of the server's list; '' for a draft without an order. Never sent:
  /// the server takes it from the order itself.
  final String paymentMethod;

  List<Map<String, Object?>> linesWire() => [for (final l in lines) l.toWire()];

  String get serviceDay => isoDay(serviceDate);
  String get dueDay => isoDay(dueOn);
}

/// A draft the server saved: its identity, its revision and its lines, each
/// with its stable identity.
class StandaloneSaved {
  const StandaloneSaved({
    required this.draftId,
    required this.revision,
    required this.lines,
  });

  factory StandaloneSaved.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'save_standalone_invoice_draft_v1');
    return StandaloneSaved(
      draftId: r.string('draft_id'),
      revision: r.integer('revision'),
      lines: r.objects('lines', StandaloneLine.fromJson),
    );
  }

  final String draftId;
  final int revision;
  final List<StandaloneLine> lines;
}

/// #5004 -- the draft a project's billing made: the saved draft and the terms it starts from.
class StandaloneProjectDraft {
  const StandaloneProjectDraft({
    required this.saved,
    required this.customer,
    required this.day,
    required this.due,
    required this.reference,
    required this.order,
  });

  factory StandaloneProjectDraft.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'project_work_v1.draft');
    return StandaloneProjectDraft(
      saved: StandaloneSaved.fromJson(json),
      customer: r.string('customer'),
      day: r.dateTime('day'),
      due: DateTime.tryParse(r.raw('due')?.toString() ?? ''),
      reference: r.string('reference'),
      order: r.string('order'),
    );
  }

  final StandaloneSaved saved;

  /// The customer's subject id.
  final String customer;
  final DateTime day;
  final DateTime? due;
  final String reference;
  final String order;
}

/// The invoice an issue made.
class StandaloneIssued {
  const StandaloneIssued({
    required this.invoiceId,
    required this.number,
    required this.replayed,
  });

  factory StandaloneIssued.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'issue_standalone_invoice_v1');
    return StandaloneIssued(
      invoiceId: r.string('invoice_id'),
      number: r.string('number'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String invoiceId;

  /// The number the invoice froze; null when the invoice was found by its
  /// receipt, which does not carry it.
  final String? number;

  /// True when the server recognised the request and answered the invoice an
  /// earlier attempt made.
  final bool replayed;
}

/// What a person does to a standalone draft: each call is the server's own
/// decision; a lost answer to [issue] is never retried by the port.
abstract interface class StandaloneInvoiceCommands {
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  });

  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  });

  /// Issues the CONFIRMED revision under [requestId]; the same id never acts twice.
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  });

  /// #4558 -- issues a credit note of the issued invoice [invoiceId] for [lines] (each a line of it and the quantity
  /// credited) under [requestId]; the same id never acts twice. [reason] is a code of [CreditNoteReason] or a person's own
  /// words, [goods] where its goods go (null: back where they came from). Answers the credit note.
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  });

  /// The figures of that credit note before it is issued; nothing is kept.
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  });
}

/// #4418 -- the built-in unit codes a line's unit is read by: a piece, and a square metre.
const lineUnitPiece = 'piece';
const lineUnitSquareMetre = 'm2';

/// #4418 -- the business units' hour (0951), which the composer's own hour stands for.
const lineUnitHour = 'h';

/// #4817 -- the composer's own units by their code: its hour and its job (its piece is [lineUnitPiece]).
const lineUnitComposerHour = 'hour';
const lineUnitJob = 'job';

/// #5281 -- the composer's day.
const lineUnitDay = 'day';

/// The week, the month, the year and the flat rate a free line may be sold in.
const lineUnitWeek = 'week';
const lineUnitMonth = 'month';
const lineUnitYear = 'year';
const lineUnitFlatRate = 'flat';
