// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 (CS4) -- the till: the counter receipt as the screen needs it. The server (#4184/#4185) prices a basket
// (`counter_receipt_draft_v1`), numbers and takes tenders in ONE command (`counter_receipt_finalize_v1`) and says
// whether the country allows any of it (`counter_readiness_v1`); this file is what it answers and the port the till
// uses. Amounts are MINOR units; a quantity is an exact decimal string; nothing here prices a line.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'counter_receipt_document.dart';
import 'till_commissioning.dart';
import 'till_line.dart';
import 'till_sold.dart' show TillSold;

export 'till_commissioning.dart';
export 'till_discount_approval.dart';
export 'till_line.dart';
export 'till_lots.dart';
export 'till_returns.dart';
export 'till_sold.dart';
export 'till_stock.dart';

/// One operation of the counter in the business's country, under the case the owner declared, with the evidence the
/// registry names for it (#4184): its specification, version and effective date, the adapter, the proof, and whether a tax professional confirmed it.
/// #4418 -- an operation of the counter as a country's registry names it, decoded once.
enum CounterOperation {
  issueReceipt('issue_receipt'),
  correctReceipt('correct_receipt'),
  reconcileTender('reconcile_tender'),
  signFiscal('sign_fiscal'),
  exportFiscal('export_fiscal'),

  /// #4970 -- taking the payment of an invoice already issued.
  settleInvoice('settle_invoice'),

  /// An operation a newer server names and this app does not know (#3730): shown as its own name, never needed to sell.
  unknown('');

  const CounterOperation(this.wire);

  /// The name the registry stores.
  final String wire;

  /// The operations the till needs to sell: issuing a receipt and reconciling a tender.
  static const Set<CounterOperation> selling = {issueReceipt, reconcileTender};

  /// [raw] as this app reads it; a name it does not know is [unknown].
  static CounterOperation fromWire(String? raw) {
    for (final o in values) {
      if (o != unknown && o.wire == raw) return o;
    }
    return unknown;
  }
}

class TillOperation {
  const TillOperation({
    required this.operation,
    required this.outcome,
    required this.reason,
    required this.note,
    this.specification = '',
    this.specificationVersion = '',
    this.effectiveFrom = '',
    this.adapter = '',
    this.evidence = '',
    this.confirmed = false,
  });

  /// `issue_receipt`, `correct_receipt`, `reconcile_tender`, `sign_fiscal`, `export_fiscal`.
  final String operation;

  /// [operation] as this app reads it.
  CounterOperation get kind => CounterOperation.fromWire(operation);

  /// `supported` or `unavailable`.
  final String outcome;

  /// Why it is unavailable: `unavailable` (the registry says so) or `adapter_missing`; empty when supported.
  final String reason;
  final String note;

  /// The authoritative text the row rests on, its version and the day it took effect.
  final String specification;
  final String specificationVersion;
  final String effectiveFrom;

  /// The implementation that carries the operation; empty when none does.
  final String adapter;

  /// What proves the row: the tests of the implementation, or why there is none.
  final String evidence;

  /// Whether a tax professional confirmed the row: false for every row today.
  final bool confirmed;

  bool get supported => outcome == 'supported';

  /// The same operation with the registry's [text] of evidence.
  TillOperation withEvidence(String text) => TillOperation(
    operation: operation,
    outcome: outcome,
    reason: reason,
    note: note,
    specification: specification,
    specificationVersion: specificationVersion,
    effectiveFrom: effectiveFrom,
    adapter: adapter,
    evidence: text,
    confirmed: confirmed,
  );

  factory TillOperation.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_readiness.operations');
    return TillOperation(
      operation: r.string('operation'),
      outcome: r.string('outcome'),
      reason: r.stringOr('reason'),
      note: r.stringOr('note'),
      specification: r.textOrAbsent('specification') ?? '',
      specificationVersion: r.textOrAbsent('specification_version') ?? '',
      effectiveFrom: r.textOrAbsent('effective_from') ?? '',
      adapter: r.textOrAbsent('adapter') ?? '',
      evidence: r.textOrAbsent('evidence') ?? '',
      confirmed: r.isTrue('confirmed'),
    );
  }
}

/// Whether the till may sell here: `ready` needs every applicable mandatory operation supported and (#4932) the
/// till commissioned, by its evidence or the owner's exemption, with no TSE outage past its cutoff.
class TillReadiness {
  const TillReadiness({required this.country, required this.fiscalObligation, required this.ready, required this.operations,
      this.commissioning = TillCommissioning.none, this.tills = const [], this.outages = const [], this.owner = false, this.details = false,
      this.operationsReady, this.mode = TillCommissioningMode.unknown});

  final String country;

  /// `none` or `register_required` (the owner's declaration, `counter.fiscal_obligation`).
  final String fiscalObligation;
  final bool ready;
  final List<TillOperation> operations;

  /// #4932 -- the business's commissioning, each till's own, the open TSE outages, and whether the reader is the owner.
  final TillCommissioning commissioning;
  final List<TillCommissioningTill> tills;
  final List<TillOutage> outages;
  final bool owner;

  /// The reader sees the details (evidence references, the exemption's basis): the owner and who manages the sites.
  final bool details;

  /// Every applicable mandatory operation is supported (null from a server before 1185: [ready] alone), and whether the
  /// commissioning only warns.
  final bool? operationsReady;
  final TillCommissioningMode mode;

  /// The till may sell: ready, or its operations ready while the commissioning only warns (then it says what is missing).
  bool get sells => ready || ((operationsReady ?? false) && mode == TillCommissioningMode.warn);

  /// The registry names no operation for this country under this declaration: nothing is supported, nothing guessed.
  bool get unknownCountry => operations.every((o) => o.reason == 'no_row');

  /// The same readiness over [ops] (the operations with their registry's evidence).
  TillReadiness withOperations(List<TillOperation> ops) => TillReadiness(country: country, fiscalObligation: fiscalObligation,
      ready: ready, operations: ops, commissioning: commissioning, tills: tills, outages: outages, owner: owner, details: details,
      operationsReady: operationsReady, mode: mode);

  /// The operations that block selling: the ones the till needs and the country does not allow.
  List<TillOperation> get blocking => [
    for (final o in operations)
      if (!o.supported && CounterOperation.selling.contains(o.kind)) o,
  ];

  factory TillReadiness.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_readiness');
    return TillReadiness(
      country: r.stringOr('country'),
      fiscalObligation: r.stringOr('fiscal_obligation', 'register_required'),
      ready: r.boolOr('ready', fallback: false),
      operations: [for (final o in r.listOrAbsent('operations')) TillOperation.fromJson(o)],
      commissioning: TillCommissioning.fromJson(r.raw('commissioning')),
      tills: [for (final t in r.listOrAbsent('tills')) TillCommissioningTill.fromJson(t)],
      outages: [for (final o in r.listOrAbsent('outages')) TillOutage.fromJson(o)],
      owner: r.isTrue('owner'),
      details: r.isTrue('details'),
      operationsReady: r.raw('operations_ready') is bool ? r.isTrue('operations_ready') : null,
      mode: TillCommissioningMode.fromWire(r.stringOrNull('mode')),
    );
  }
}

/// #4436 -- what a code scanned at the till rings up: an item, one piece of an item by its tag, or nothing.
sealed class TillScan {
  const TillScan();
}

/// An item: one more of it, as a tap on its key.
class TillScanItem extends TillScan {
  const TillScanItem(this.key);

  final TillKey key;
}

/// One piece of an item tracked piece by piece, by its tag: the sale takes that piece.
class TillScanPiece extends TillScan {
  const TillScanPiece(this.key, this.tag);

  final TillKey key;
  final String tag;
}

/// #4372 -- a tag on a batch: one of its item, sold from that batch.
class TillScanLot extends TillScan {
  const TillScanLot(this.key, {required this.lotId, required this.lotCode});

  final TillKey key;
  final String lotId;

  /// The batch's code, as the basket names it.
  final String lotCode;
}

/// A code that names nothing the till sells.
class TillScanUnknown extends TillScan {
  const TillScanUnknown(this.code);

  final String code;
}

/// The server sends totals as strings and per-line amounts as integers: both read as minor units.
int _minor(JsonReader r, String key) => int.parse('${r.raw(key)}');

/// What the basket totals to, in minor units.
class TillTotals {
  const TillTotals({required this.netMinor, required this.taxMinor, required this.grossMinor, required this.currency});

  final int netMinor;
  final int taxMinor;
  final int grossMinor;
  final String currency;

  factory TillTotals.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_receipt.totals');
    return TillTotals(
      netMinor: _minor(r, 'net_minor'),
      taxMinor: _minor(r, 'tax_minor'),
      grossMinor: _minor(r, 'gross_minor'),
      currency: r.stringOr('currency'),
    );
  }
}

/// A priced line of the draft, as the server froze it.
class TillPricedLine {
  const TillPricedLine({required this.label, required this.grossMinor, required this.quantity, this.lineId, this.hasAmount = true, this.returned});

  final String label;
  final int grossMinor;
  final String quantity;

  /// #4955 -- the id the till sent the line under, as the server answers it; null from an answer that names none.
  final String? lineId;

  /// #4955 -- whether the answer gave the line's amount (an answer without one is not a price).
  final bool hasAmount;

  /// #4955 -- whether the server priced it as brought back; null when the answer does not say.
  final bool? returned;
}

/// The priced basket: nothing numbered, nothing taken.
class TillDraft {
  const TillDraft({required this.receiptId, required this.revision, required this.totals, required this.lines, required this.issueReceipt, this.note = ''});

  final String receiptId;
  final int revision;
  final TillTotals totals;
  final List<TillPricedLine> lines;

  /// `supported`, `unavailable`, `adapter_missing` or `no_row`.
  final String issueReceipt;

  /// #4583 -- the customer's note the receipt prints, as the server kept it (trimmed); empty for none.
  final String note;

  factory TillDraft.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_receipt_draft');
    final lines = <TillPricedLine>[];
    for (final l in r.listOrAbsent('lines')) {
      final x = JsonReader.of(l, context: 'counter_receipt_draft.lines');
      final commercial = x.objectOrAbsent('commercial');
      final amount = x.intOrNull('amount_cents');
      lines.add(
        TillPricedLine(
          label: x.stringOr('label'),
          grossMinor: amount ?? 0,
          quantity: commercial.stringOr('quantity'),
          lineId: commercial.stringOrNull('line_id'),
          hasAmount: amount != null,
          returned: x.boolOr('returned', fallback: false),
        ),
      );
    }
    return TillDraft(
      receiptId: r.string('receipt_id'),
      revision: r.integer('revision'),
      totals: TillTotals.fromJson(r.raw('totals')),
      lines: lines,
      issueReceipt: r.stringOr('issue_receipt', 'supported'),
      note: r.stringOr('note'),
    );
  }
}

/// #4583 -- the longest customer's note a sale keeps, in characters: the server refuses a longer one.
const tillNoteMaxLength = 500;

/// #4583 -- the customer a counter sale is made to: one of the business's members, by id and the name the till shows.
class TillCustomer {
  const TillCustomer({required this.id, required this.name});

  final String id;
  final String name;

  @override
  bool operator ==(Object other) => other is TillCustomer && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

/// What a draft carries besides its lines: the till the sale is made on, and (#4583) its customer and the customer's note.
class TillDraftHeader {
  const TillDraftHeader({this.tillId, this.note = '', this.customerId});

  /// The till the sale is made on: a business that runs till sessions needs one with an open session.
  final String? tillId;

  /// The customer's note the receipt prints; empty for none.
  final String note;

  /// #4583 -- the member the sale is made to (the receipt's customer); null for a sale to nobody named.
  final String? customerId;

  Map<String, Object?> toJson() => {
    'till_id': ?tillId,
    if (note.trim().isNotEmpty) 'note': note.trim(),
    'financial_subject_id': ?customerId,
  };
}

/// A tender: `cash` or `other`, an exact amount in minor units; or (#4185) an accepted card authorization of the sale, named by its [tenderId] (the server knows its amount).
class TillTender {
  const TillTender({required this.kind, required this.amountMinor, this.tenderId, this.cashGivenMinor});

  final String kind;
  final int amountMinor;
  final String? tenderId;

  /// #4971 -- the cash the customer handed over for a cash tender; the server keeps it with the change (given minus
  /// [amountMinor]) on the tender, and the drawer counts [amountMinor] only.
  final int? cashGivenMinor;

  Map<String, Object?> toJson() => tenderId != null
      ? {'tender_id': tenderId}
      : {'kind': kind, 'amount_minor': amountMinor, if (kind == 'cash' && cashGivenMinor != null) 'cash_given_minor': cashGivenMinor};
}

/// #4185 -- a card authorization asked of the terminal for a sale: the server's record of it, before any answer.
class TillCardAsked {
  const TillCardAsked({required this.tenderId, required this.providerKey, required this.amountMinor});

  final String tenderId;

  /// The key the authorization is asked under: typed on the terminal, and what its journal is searched for.
  final String providerKey;
  final int amountMinor;

  factory TillCardAsked.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_tender_request');
    return TillCardAsked(tenderId: r.string('tender_id'), providerKey: r.stringOr('provider_key'), amountMinor: r.intOrNull('amount_minor') ?? 0);
  }
}

/// The till's server: readiness, a priced draft, and the one command that numbers a receipt and takes its tenders.
/// A refusal arrives as the server's own error (`knownRefusalText` says it in words).
abstract interface class TillPort {
  Future<TillReadiness> readiness(String workspaceId);

  /// Prices [lines]; [receiptId] and [expectedRevision] replace the lines of an open draft, both null make a new one.
  /// [header] names the till the sale is made on and the customer's note.
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()});

  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders});

  /// #4184 -- the finalized receipt [receiptId] as its frozen document, read by the versioned reader.
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId);
  /// #4185 -- records that a card authorization of [amountMinor] is asked for the open draft [receiptId].
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor});

  /// #4185 -- records the terminal's answer to [tenderId]: `accepted`, `refused` or `unknown`; answers the state and
  /// whether the money waits for a reconciliation (`needed`).
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId, required String tenderId, required String outcome, String providerRef = ''});
}

/// #4366 -- an item the till offers as a key: what a tap rings up.
class TillKey {
  const TillKey({
    required this.id,
    required this.name,
    required this.unit,
    this.grossMinor,
    this.category,
    this.categoryOrder,
    this.colour,
    this.minAge,
    this.weighed = false,
    this.depositItemId,
    this.inStock,
    this.vatPercent,
    this.currency = '',
  });

  final String id;
  final String name;
  final String unit;

  /// #4820 -- the currency of [grossMinor], for the price the key shows; empty: the key shows no price.
  final String currency;

  /// #4373 -- the item's price, gross, minor units of one unit, when the route knows it: what the till falls back on when it sells
  /// offline. The server prices every online sale; this is never used for one.
  final int? grossMinor;

  /// The group of keys it sits under (the name of the item's till category); null for the keys without one.
  final String? category;

  /// #4530 -- where [category] stands in the business's list of till categories; null where the list does not say.
  final int? categoryOrder;

  /// The key's colour as `#rrggbb`, or null for the default.
  final String? colour;

  /// The age a customer must be, confirmed by the operator on the line; null when there is no limit.
  final int? minAge;

  /// Sold by weight: the key asks the weight in [unit] instead of ringing up one.
  final bool weighed;

  /// The item whose deposit is added with this one, or null.
  final String? depositItemId;
  final String? inStock; // #4520 -- how many are in stock, in [unit], for an item that shows it at the till; null for one that does not

  /// #4373 -- the VAT rate in [grossMinor] as decimal text (`20`, `5.5`), when the route knows it: what an offline receipt states.
  final String? vatPercent;
}

/// #4476 -- a copy of a finalized receipt, printed again: counted by the server and never numbered again. Its number
/// among the copies (1, 2, ...) is what the copy shows.
abstract interface class TillCopyPort {
  Future<int> copy(String workspaceId, {required String requestId, required String receiptId});
}

/// The copy's number in the server's answer (`copy_no`).
int tillCopyNumberOf(Object? json) => JsonReader.of(json, context: 'counter_receipt_copy').integer('copy_no');

/// #4418 -- the owner's declaration of a fiscal obligation for the till.
enum FiscalObligation {
  none('none'),
  registerRequired('register_required');

  const FiscalObligation(this.wire);
  final String wire;

  static FiscalObligation? fromWire(String raw) =>
      values.where((o) => o.wire == raw).firstOrNull;
}

/// #4418 -- why the registry gives an operation as unavailable.
enum TillUnavailableReason {
  unavailable('unavailable'),
  adapterMissing('adapter_missing'),

  /// #4371 -- the adapter exists but what it needs is off in this business (the French journal, `counterIscaFr`).
  adapterOff('adapter_off'),

  /// The registry has no row for this operation in this country and case: nothing is known, so it reads unknown,
  /// never unavailable.
  noRow('no_row');

  const TillUnavailableReason(this.wire);
  final String wire;

  static TillUnavailableReason? fromWire(String raw) =>
      values.where((r) => r.wire == raw).firstOrNull;
}
