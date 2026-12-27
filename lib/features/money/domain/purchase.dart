// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'document_exchange_rate.dart';
import 'purchase_bill_category.dart';
import 'purchase_booking.dart';
import 'purchase_draft.dart';
import 'purchase_line.dart';
import 'purchase_obligation.dart';
import 'purchase_tax_points.dart';
import 'purchase_withdrawal.dart';
import 'supplier_credit.dart';
import 'supplier_credit_note.dart';

export 'document_exchange_rate.dart';
export 'own_decision.dart';
export 'purchase_bill_category.dart';
export 'purchase_booking.dart';
export 'purchase_draft.dart';
export 'purchase_line.dart';
export 'purchase_match.dart';
export 'purchase_obligation.dart';
export 'purchase_withdrawal.dart';
export 'supplier_credit.dart';
export 'supplier_credit_note.dart';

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
    this.taxMissing = false,
    this.purpose,
    this.withdrawal,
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
    var taxMissing = false;
    final purposes = <PurchasePurpose>{};
    for (final key in const ['purchase_lines', 'lines']) {
      for (final l in r.listOrAbsent(key)) {
        final line = JsonReader.of(l, context: 'purchase line');
        gross += line.integer('gross_cents');
        if (line.stringOrNull('recognition_kind') case final kind?) purposes.add(PurchasePurpose.fromWire(kind));
        final n = line.intOrNull('net_cents');
        final t = line.intOrNull('tax_cents');
        net = net == null || n == null ? null : net + n;
        tax = tax == null || t == null ? null : tax + t;
        taxMissing |= (t ?? 0) > 0 && ((line.doubleOrNull('tax_rate_percent') ?? 0) <= 0 || line.intOrNull('recoverable_tax_cents') == null);
      }
    }
    return PurchaseSummary(
      grossCents: gross,
      netCents: net,
      taxCents: tax,
      purpose: purposes.singleOrNull,
      receipts: r.listOrAbsent('purchase_sources').length,
      taxMissing: taxMissing && PurchaseKind.of(r.stringOrNull('kind')) != PurchaseKind.memberReceipt && r.stringOr('legacy_qualification', 'none') == 'none',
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
      // the detail names the supplier as a record of its own
      supplierId: r.stringOrNull('supplier_id') ?? r.objectOrNull('supplier')?.stringOrNull('id'),
      categoryId: r.stringOrNull('category_id'),
      withdrawal: PurchaseWithdrawal.ofDocument(r),
    );
  }

  final String id;

  /// #5282 -- the expense category the document is filed under; null when it names none.
  final String? categoryId;

  /// The supplier the document is filed under; null when it names none.
  final String? supplierId;

  /// Whether a bill or credit note has a line with VAT whose rate or deductible share nobody stated.
  final bool taxMissing;

  /// What the document is for; null when its lines differ or do not say it.
  final PurchasePurpose? purpose;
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

  /// What withdrew the bill, on the bill and on the document that withdraws it; null for every other document.
  final PurchaseWithdrawal? withdrawal;

  /// The document the app wrote to withdraw a bill. It has the kind of a credit note, so that every sum counts it with the
  /// sign turned, but nobody gave it and nobody can apply it.
  bool get withdraws => withdrawal?.id == id;

  /// A bill the app wrote that gave way to the supplier's invoice.
  bool get withdrawn => withdrawal?.billId == id;

  /// A credit note of a supplier: what has the kind of one and is not a withdrawal.
  bool get isCreditNote => kind == PurchaseKind.creditNote && !withdraws;

  /// This document with the supplier's date [day].
  PurchaseSummary withOriginalDate(DateTime day) => _with(originalDate: day);

  /// This document with what withdrew it.
  PurchaseSummary withWithdrawal(PurchaseWithdrawal by) => _with(withdrawal: by);

  /// This document with the values given in place of its own.
  PurchaseSummary _with({DateTime? originalDate, PurchaseWithdrawal? withdrawal}) => PurchaseSummary(
    id: id,
    kind: kind,
    state: state,
    stateWire: stateWire,
    category: category,
    reference: reference,
    currency: currency,
    grossCents: grossCents,
    receivedOn: receivedOn,
    originalDate: originalDate ?? this.originalDate,
    legacy: legacy,
    supplierId: supplierId,
    categoryId: categoryId,
    netCents: netCents,
    taxCents: taxCents,
    receipts: receipts,
    taxMissing: taxMissing,
    purpose: purpose,
    withdrawal: withdrawal ?? this.withdrawal,
  );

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
    this.booking = const PurchaseBooking(),
    this.originalDocumentId,
    this.credit,
    this.correctedBill,
    this.creditNotes = const [],
    this.creditNoteRule,
  });

  factory PurchaseDetail.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase detail');
    final supplier = r.objectOrNull('supplier');
    final credit = r.objectOrNull('credit') == null ? null : SupplierCredit.fromJson(r.raw('credit'));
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
      booking: PurchaseBooking.fromJson(raw),
      originalDocumentId: r.stringOrNull('original_document_id') ?? credit?.billId,
      credit: credit,
      correctedBill: r.objectOrNull('original_document') == null ? null : CorrectedBill.fromJson(r.raw('original_document')),
      creditNotes: [for (final n in r.listOrAbsent('credit_notes')) BillCreditNote.fromJson(n)],
      creditNoteRule: r.objectOrNull('credit_note_rule') == null ? null : CreditNoteRule.fromJson(r.raw('credit_note_rule')),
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

  /// The bill a credit note was written for.
  final String? originalDocumentId;

  /// What an applied credit note did; null for every other document and from a server that does not say.
  final SupplierCredit? credit;

  /// The bill a credit note names, with its number; null for every other document.
  final CorrectedBill? correctedBill;

  /// On a bill, the credit notes that name it, by their date.
  final List<BillCreditNote> creditNotes;

  /// On an approved bill, who may apply a note for it; null for a person who may record none.
  final CreditNoteRule? creditNoteRule;

  /// What the books take from the document beside its lines.
  final PurchaseBooking booking;

  /// The day the document is booked and its tax counts; null while none is known.
  DateTime? get bookedOn => booking.bookedOn ?? summary.originalDate ?? summary.receivedOn;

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
      taxMissing: purchaseTaxProblem(this)?.blocksLedger ?? false,
      purpose: {for (final l in lines) l.purpose}.singleOrNull,
      withdrawal: s.withdrawal,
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

  /// Applies a drafted credit note to the bill it names (another person than
  /// the one who captured it), also when that bill is held or paid: what is
  /// above the rest of the bill is owed by the supplier. Returns the new state.
  Future<PurchaseState> applyCreditNote(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  );

  /// Settles a part of an open payable with what its supplier owes, and
  /// returns the payable as it now stands. [reverseAllocation] gives it back.
  Future<PurchaseObligation> useSupplierCredit(String workspaceId, SupplierCreditCommand command);

  /// What the suppliers owe the business: what is not used up first, the
  /// newest first.
  Future<List<SupplierCredit>> fetchSupplierCredits(String workspaceId);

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
