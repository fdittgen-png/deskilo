// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'document_exchange_rate.dart';
import 'purchase_bill_category.dart';
import 'purchase_draft.dart';
import 'purchase_obligation.dart';

export 'document_exchange_rate.dart';
export 'own_decision.dart';
export 'purchase_bill_category.dart';
export 'purchase_draft.dart';
export 'purchase_match.dart';
export 'purchase_obligation.dart';

/// The permission that captures supplier bills; pinned to
/// `WorkspacePermission.managePurchases.wireName` by test, so the money
/// screen asks for it without importing the workspace permission catalogue.
const purchaseManagePermission = 'managePurchases';

/// Likewise for recording cash paid out (`recordOutgoingPayments`) and for
/// deciding a purchase (`approveExpenses`).
const purchasePayPermission = 'recordOutgoingPayments';
const purchaseDecidePermission = 'approveExpenses';
const purchaseOffsetPermission = 'issueInvoices';

/// What a purchase document is: a supplier bill, a credit note, or the
/// receipt of something a member paid (the expense flow's own document).
enum PurchaseKind {
  bill('bill'),
  creditNote('credit_note'),
  memberReceipt('member_receipt');

  const PurchaseKind(this.wire);

  final String wire;

  static PurchaseKind of(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => memberReceipt);
}

/// Where a document stands. Only the expense validation decides a member
/// receipt; a supplier bill stays a draft until its payable exists.
enum PurchaseState {
  draft,
  pending,
  approved,
  rejected,
  cancelled,

  /// #3730 — a state a newer server sent and this app does not know: the
  /// document is read (its text is kept in [PurchaseSummary.stateWire]) and
  /// allows nothing — never an editable draft, never one waiting for a
  /// decision.
  unknown;

  static PurchaseState of(String? s) =>
      values.firstWhere((v) => v != unknown && v.name == s, orElse: () => unknown);
}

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

  bool get taxStated => taxCents != null;
}

/// The evidence behind a document: the expense event it came from, a
/// received supplier invoice.
class PurchaseSource {
  const PurchaseSource({
    required this.kind,
    required this.id,
    required this.role,
    this.reference = '',
  });

  factory PurchaseSource.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase source');
    return PurchaseSource(
      kind: r.string('source_kind'),
      id: r.string('source_id'),
      role: r.stringOr('role'),
      reference: r.stringOr('original_reference'),
    );
  }

  final String kind;
  final String id;
  final String role;
  final String reference;

  /// #4418 -- a received supplier invoice from the e-invoicing inbox, rather than an expense.
  bool get fromInbox => kind == _inbox;
  static const _inbox = 'inbox';
}

/// A document as the list shows it.
class PurchaseSummary {
  const PurchaseSummary({
    required this.id,
    required this.kind,
    required this.state,
    required this.category,
    required this.reference,
    required this.currency,
    this.stateWire = '',
    this.grossCents = 0,
    this.receivedOn,
    this.originalDate,
    this.legacy = false,
    this.supplierId,
    this.categoryId,
    this.netCents,
    this.taxCents,
    this.receipts = 0,
  });

  /// A table row (lines embedded as `purchase_lines`) or a detail document
  /// (lines as `lines`).
  factory PurchaseSummary.fromRow(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase');
    var gross = 0;
    // #3614/#3615 — net and VAT are summed only when every line states them:
    // an unstated part is never a zero.
    int? net = 0;
    int? tax = 0;
    for (final key in const ['purchase_lines', 'lines']) {
      for (final l in r.listOrAbsent(key)) {
        final line = JsonReader.of(l, context: 'purchase line');
        gross += line.integer('gross_cents');
        final n = line.intOrNull('net_cents');
        final t = line.intOrNull('tax_cents');
        net = net == null || n == null ? null : net + n;
        tax = tax == null || t == null ? null : tax + t;
      }
    }
    return PurchaseSummary(
      grossCents: gross,
      netCents: net,
      taxCents: tax,
      receipts: r.listOrAbsent('purchase_sources').length,
      id: r.string('id'),
      kind: PurchaseKind.of(r.stringOrNull('kind')),
      state: PurchaseState.of(r.stringOrNull('state')),
      stateWire: r.stringOr('state'),
      category: r.stringOr('category'),
      reference: r.stringOr('original_reference'),
      currency: r.stringOr('currency'),
      receivedOn: DateTime.tryParse(r.stringOr('received_on')),
      originalDate: DateTime.tryParse(r.stringOr('original_date')),
      legacy: r.stringOr('legacy_qualification', 'none') != 'none',
      supplierId: r.stringOrNull('supplier_id'),
      categoryId: r.stringOrNull('category_id'),
    );
  }

  final String id;

  /// #5282 -- the expense category the document is filed under; null when it names none.
  final String? categoryId;

  /// The supplier the document is filed under; null when it names none.
  final String? supplierId;
  final PurchaseKind kind;
  final PurchaseState state;

  /// The state as the server wrote it: what an [PurchaseState.unknown]
  /// document shows ('' for one built here).
  final String stateWire;
  final String category;
  final String reference;
  final String currency;

  /// The sum of the lines' gross amounts.
  final int grossCents;
  final DateTime? receivedOn;

  /// #2365 — the date the supplier put on the document: the day its entry
  /// is booked.
  final DateTime? originalDate;

  /// Filed before the purchase document existed: its supplier, date and
  /// classification are not verified.
  final bool legacy;

  /// #3615 — the lines' net and VAT; null when a line does not state it.
  final int? netCents;
  final int? taxCents;

  /// #3615 — the evidence filed with it (a receipt, a scan, an e-invoice).
  final int receipts;

  /// The day the document is dated: the supplier's, else when it came in.
  DateTime? get dated => originalDate ?? receivedOn;
}

/// One document with its lines, evidence and supplier, as the server read it.
class PurchaseDetail {
  const PurchaseDetail({
    required this.summary,
    required this.revision,
    required this.lines,
    required this.sources,
    this.obligations = const [],
    this.supplierName,
    this.supplierNumber,
    this.dueOn,
  });

  factory PurchaseDetail.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase detail');
    final supplier = r.objectOrNull('supplier');
    return PurchaseDetail(
      summary: PurchaseSummary.fromRow(raw),
      revision: r.integer('revision'),
      lines: [for (final l in r.list('lines')) PurchaseLine.fromJson(l)],
      sources: [for (final s in r.list('sources')) PurchaseSource.fromJson(s)],
      obligations: [
        for (final o in r.list('obligations')) PurchaseObligation.fromJson(o),
      ],
      supplierName: supplier?.stringOrNull('name'),
      supplierNumber: supplier?.stringOrNull('supplier_number'),
      dueOn: DateTime.tryParse(r.stringOr('due_on')),
    );
  }

  final PurchaseSummary summary;
  final int revision;
  final List<PurchaseLine> lines;
  final List<PurchaseSource> sources;

  /// What the space owes for this document; a member sees only their own.
  final List<PurchaseObligation> obligations;
  final String? supplierName;
  final String? supplierNumber;
  final DateTime? dueOn;

  int get grossCents => lines.fold(0, (sum, l) => sum + l.grossCents);

  /// Some line did not state its tax: the tax total is partial.
  bool get taxPartial => lines.any((l) => !l.taxStated);

  int get taxCents => lines.fold(0, (sum, l) => sum + (l.taxCents ?? 0));

  /// #3615 — this document as the purchase list reads it: the lines' net
  /// and VAT (null when a line does not state them) and its evidence.
  PurchaseSummary get listed {
    final s = summary;
    final netStated = lines.every((l) => l.netCents != null);
    return PurchaseSummary(
      id: s.id,
      kind: s.kind,
      state: s.state,
      category: s.category,
      reference: s.reference,
      currency: s.currency,
      grossCents: grossCents,
      receivedOn: s.receivedOn,
      originalDate: s.originalDate,
      legacy: s.legacy,
      supplierId: s.supplierId,
      categoryId: s.categoryId,
      netCents: netStated
          ? lines.fold<int>(0, (a, l) => a + l.netCents!)
          : null,
      taxCents: taxPartial ? null : taxCents,
      receipts: sources.length,
    );
  }
}

/// The purchase documents of a workspace and their commands.
abstract interface class PurchaseRepository {
  /// Newest first; the server shows a member their own and a manager all.
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId);

  Future<PurchaseDetail> fetchDetail(String workspaceId, String purchaseId);

  /// #2573 — links a received supplier invoice of the e-invoice inbox to
  /// [purchaseId] as its evidence; a stale [revision] is refused.
  Future<void> linkInboxDocument(
    String workspaceId,
    String purchaseId, {
    required int revision,
    required String documentId,
    required String requestId,
  });

  /// #2573 — the document a source was filed as (an expense request's
  /// event is filed as a member receipt), or null when there is none the
  /// reader may see.
  Future<String?> purchaseFiledFrom(
    String workspaceId, {
    required String sourceKind,
    required String sourceId,
  });

  /// What the space owes for approved purchases, newest first: a member sees
  /// their own claims, a manager all. [kind] narrows to members or suppliers.
  Future<List<PayableRow>> fetchPayables(
    String workspaceId, {
    CreditorKind? kind,
  });

  /// Records cash paid against a member's claim. The same request id with
  /// the same entries answers the original; returns the claim as it now
  /// stands.
  Future<PurchaseObligation> recordReimbursement(
    String workspaceId,
    ReimbursementCommand command,
  );

  /// Sends a draft to approval: a supplier bill to a second person, a
  /// member's receipt to the expense validation. Returns the new state.
  Future<PurchaseState> submitBill(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  );

  /// Approves or rejects a bill awaiting approval (another person than its
  /// submitter). A rejection carries its reason. Returns the new state.
  Future<PurchaseState> decideBill(
    String workspaceId,
    String purchaseId,
    int revision, {
    required bool approve,
    required String reason,
    required String requestId,
  });

  /// Applies a drafted credit note to the payable of the bill it reverses
  /// (another person than the one who captured it). Returns the new state.
  Future<PurchaseState> applyCreditNote(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  );

  /// Settles (all or part of) one open invoice of the claimant from their
  /// claim. Returns the claim as it now stands.
  Future<PurchaseObligation> offsetClaim(String workspaceId, ClaimOffset offset);

  /// Reverses a recorded payment: the credit is whole again. Returns the
  /// claim as it now stands.
  Future<PurchaseObligation> reverseAllocation(
    String workspaceId, {
    required String allocationId,
    required int revision,
    required String reason,
    required String requestId,
  });

  /// #4968 -- releases a supplier's payable held for a variance (a person who approves expenses, with a reason, at
  /// its revision). Returns the payable as it now stands, open to its payments.
  Future<PurchaseObligation> releaseHold(
    String workspaceId, {
    required String obligationId,
    required int revision,
    required String reason,
    required String requestId,
  });

  /// Creates or updates a draft. The same [requestId] with the same draft
  /// returns the committed result, so a retry never doubles it. Returns the
  /// purchase id.
  Future<String> saveDraft(
    String workspaceId,
    String requestId,
    PurchaseDraft draft,
  );

  /// Files the draft bill [change] names under its category and changes nothing else; the same [requestId] answers
  /// what it answered. Returns the bill's next revision and category. A bill no longer a draft (DKD01), a stale
  /// revision (DK409) and a category the business does not offer (DKX01) are refused.
  Future<PurchaseCategorySet> setBillCategory(String workspaceId, String requestId, PurchaseBillCategoryChange change);

  /// #2573 — the sites, levels and offices a purchase line can name, sites
  /// first, each level followed by its offices.
  Future<List<PurchasePlace>> fetchPlaces(String workspaceId);

  /// The exchange rate recorded with a purchase in another currency than
  /// the space's; null when none is.
  Future<DocumentExchangeRate?> fetchExchangeRate(
    String workspaceId,
    String purchaseId,
  );

  /// Records the rate of a purchase in another currency, or corrects it
  /// while the purchase awaits its approval; an approved purchase's rate
  /// is fixed. Returns the rate as stored.
  Future<DocumentExchangeRate> recordExchangeRate(
    String workspaceId,
    String purchaseId,
    ExchangeRateEntry entry,
  );

  /// The sources a rate may name (the reference list), in display order.
  Future<List<String>> fetchExchangeRateSources();
}
