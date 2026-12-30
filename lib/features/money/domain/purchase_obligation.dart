// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'purchase.dart';

/// Who is owed: a member who paid out of pocket, or a supplier.
enum CreditorKind {
  member('member'),
  supplier('supplier');

  const CreditorKind(this.wire);

  final String wire;

  static CreditorKind of(String s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => member);
}

/// Where a claim stands. `held`: a supplier bill whose amount differs from the
/// goods accepted beyond the tolerance waits for its release (#4968, 1152);
/// `cancelled` has no producer yet, the server may already say it.
enum ObligationState {
  open,
  held,
  cancelled;

  static ObligationState of(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => open);
}

/// The invoice that carried a member's credit.
class AppliedInvoice {
  const AppliedInvoice({
    required this.id,
    required this.number,
    required this.totalCents,
  });

  factory AppliedInvoice.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'applied invoice');
    return AppliedInvoice(
      id: r.string('id'),
      number: r.string('number'),
      totalCents: r.integer('total_cents'),
    );
  }

  final String id;
  final String number;

  /// Negative: the invoice became a credit note.
  final int totalCents;
}

/// One movement against a claim: a payment recorded, or its reversal (a
/// negative amount). History: never edited.
class SettlementAllocation {
  const SettlementAllocation({
    required this.id,
    required this.isReversal,
    this.isOffset = false,
    this.isCredit = false,
    required this.amountCents,
    required this.method,
    required this.reference,
    this.paidOn,
    this.reversed = false,
    this.supplierCreditId,
  });

  factory SettlementAllocation.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'settlement allocation');
    return SettlementAllocation(
      id: r.string('id'),
      isReversal: r.string('kind') == 'reversal',
      isOffset: r.string('kind') == 'offset',
      isCredit: r.string('kind') == 'credit',
      amountCents: r.integer('amount_cents'),
      method: r.stringOr('method'),
      reference: r.stringOr('reference'),
      paidOn: DateTime.tryParse(r.stringOr('paid_on')),
      reversed: r.boolOr('reversed', fallback: false),
      supplierCreditId: r.stringOrNull('supplier_credit_id'),
    );
  }

  final String id;
  final bool isReversal;

  /// Settled an invoice of the claimant instead of paying cash.
  final bool isOffset;

  /// A supplier's credit note lowered the payable; no money moved.
  final bool isCredit;

  /// Positive for a payment, negative for its reversal.
  final int amountCents;
  final String method;
  final String reference;
  final DateTime? paidOn;

  /// A payment that a later reversal cancelled.
  final bool reversed;

  /// What the supplier owed that settled this part, for a later bill of theirs; null for a payment and for a credit
  /// note set against its own bill.
  final String? supplierCreditId;

  /// A payment, or a use of what the supplier owes, that can still be taken back. A credit note set against its own
  /// bill stays.
  bool get reversible => !isReversal && !isOffset && (!isCredit || supplierCreditId != null) && !reversed;
}

/// What the space owes a creditor for one approved purchase. It indexes the
/// existing running-account credit; it is not an expense and not a payment.
class PurchaseObligation {
  const PurchaseObligation({
    required this.id,
    required this.purchaseId,
    required this.creditorKind,
    required this.creditorId,
    required this.amountCents,
    required this.currency,
    required this.appliedCents,
    required this.remainingCents,
    this.paidCents = 0,
    this.revision = 1,
    this.mine = false,
    ObligationOwn? own,
    this.creditorName,
    this.allocations = const [],
    this.state = ObligationState.open,
    this.dueOn,
    this.appliedInvoice,
    this.hold = const ObligationHold(),
    this.creditNotes = const [],
    this.withdrawal,
    // a claim of the reader with nothing said about it is another person's to settle
  }) : own = own ?? (mine ? const ObligationOwn() : null);

  factory PurchaseObligation.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase obligation');
    final invoice = r.objectOrNull('applied_invoice');
    return PurchaseObligation(
      id: r.string('id'),
      purchaseId: r.string('purchase_id'),
      creditorKind: CreditorKind.of(r.string('creditor_kind')),
      creditorId: r.string('creditor_id'),
      amountCents: r.integer('amount_cents'),
      currency: r.string('currency'),
      state: ObligationState.of(r.stringOrNull('state')),
      dueOn: DateTime.tryParse(r.stringOr('due_on')),
      appliedCents: r.integer('applied_cents'),
      remainingCents: r.integer('remaining_cents'),
      paidCents: r.integer('paid_cents'),
      revision: r.integer('revision'),
      mine: r.boolOr('mine', fallback: false),
      own: switch (r.objectOrNull('own')) {
        final own? => ObligationOwn.fromJson(own),
        null => null,
      },
      creditorName: r.stringOrNull('creditor_name'),
      allocations: [
        for (final a in r.list('allocations')) SettlementAllocation.fromJson(a),
      ],
      appliedInvoice: invoice == null
          ? null
          : AppliedInvoice.fromJson(r.raw('applied_invoice')),
      hold: ObligationHold(
        reason: r.stringOr('hold_reason'),
        expectedCents: r.intOrNull('hold_expected_cents'),
        releaseReason: r.stringOr('release_reason'),
      ),
      creditNotes: r.raw('credit_notes') is! List
          ? const []
          : [for (final n in r.list('credit_notes')) SupplierCredit.fromJson(n)],
      withdrawal: r.objectOrNull('withdrawal') == null ? null : PurchaseWithdrawal.fromJson(r.raw('withdrawal')),
    );
  }

  final String id;
  final String purchaseId;
  final CreditorKind creditorKind;

  /// A member id or a supplier id, by [creditorKind].
  final String creditorId;
  final int amountCents;
  final String currency;
  final ObligationState state;
  final DateTime? dueOn;
  final int appliedCents;
  final int remainingCents;

  /// Cash recorded against the claim, net of reversals.
  final int paidCents;

  /// The version a payment is recorded against; a stale one is refused.
  final int revision;

  /// The signed-in person is the creditor.
  final bool mine;

  /// Set when the next step on it is a decision on what is the reader's own: whether they may take it, or for whom it
  /// waits. Null: any person with the right takes it.
  final ObligationOwn? own;

  /// The reader may take the next step (a payment, or the release of a held one) as far as it is their own.
  bool get stepAllowed => own == null || own!.rule != null;

  /// The reader may set it off against an invoice as far as it is their own.
  bool get offsetAllowed => own == null || own!.offsetRule != null;

  /// The reader may reverse a payment recorded on it: only a claim owed to them is their own there.
  bool get reversalAllowed => !mine || stepAllowed;

  /// A supplier creditor's name (a member's is read from the members).
  final String? creditorName;
  final List<SettlementAllocation> allocations;
  final AppliedInvoice? appliedInvoice;

  /// Why it is or was held, and its release (#4968).
  final ObligationHold hold;

  /// The credit notes applied to the bill, in the order they were; none from a server that does not send them.
  final List<SupplierCredit> creditNotes;

  /// What withdrew the bill it stands for; null for every other payable.
  final PurchaseWithdrawal? withdrawal;

  /// Held for a variance: a person who approves expenses may release it, with a reason (#4968).
  bool get releasable => state == ObligationState.held && hold.reason == ObligationHold.variance;

  /// Cash may be recorded: something remains and no invoice has applied it.
  bool get payable =>
      state == ObligationState.open &&
      remainingCents > 0 &&
      appliedInvoice == null;
}

/// #4968 -- why a payable is (or was) held and how it was released.
class ObligationHold {
  const ObligationHold({this.reason = '', this.expectedCents, this.releaseReason = ''});

  /// The hold of a supplier bill whose amount differs from the goods accepted at the ordered prices.
  static const variance = 'variance';

  /// The server's word for why it was held; empty when it never was.
  final String reason;

  /// What the accepted goods left to charge when the bill was held.
  final int? expectedCents;

  /// Why it was released; empty while it is held.
  final String releaseReason;
}

/// How a payment was made.
enum PaymentMethod {
  bankTransfer('bank_transfer'),
  cash('cash'),
  card('card'),
  other('other');

  const PaymentMethod(this.wire);

  final String wire;

  /// The method [raw] names; null: one this app does not know.
  static PaymentMethod? fromWire(String raw) {
    for (final m in values) {
      if (m.wire == raw) return m;
    }
    return null;
  }
}

/// A payment to record against a claim. The same [requestId] with the same
/// entries answers the original; the server derives the actor.
class ReimbursementCommand {
  const ReimbursementCommand({
    required this.obligationId,
    required this.amountCents,
    required this.revision,
    required this.requestId,
    required this.paidOn,
    this.method = PaymentMethod.bankTransfer,
    this.reference = '',
    this.creditorKind = CreditorKind.member,
  });

  final String obligationId;
  final int amountCents;
  final int revision;
  final String requestId;
  final DateTime paidOn;
  final PaymentMethod method;
  final String reference;

  /// Whose payable it is: a member's claim or a supplier's bill.
  final CreditorKind creditorKind;

  bool sameEntriesAs(ReimbursementCommand o) =>
      obligationId == o.obligationId &&
      amountCents == o.amountCents &&
      revision == o.revision &&
      paidOn == o.paidOn &&
      method == o.method &&
      reference == o.reference &&
      creditorKind == o.creditorKind;
}

/// One line of the To-pay list: the claim and the document behind it.
class PayableRow {
  const PayableRow({required this.obligation, required this.purchase, this.paidOn});

  factory PayableRow.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'payable');
    final o = PurchaseObligation.fromJson(r.raw('obligation'));
    final p = JsonReader.of(r.raw('purchase'), context: 'payable purchase');
    return PayableRow(
      obligation: o,
      paidOn: DateTime.tryParse(r.stringOr('paid_on')),
      purchase: PurchaseSummary(
        id: o.purchaseId,
        kind: PurchaseKind.of(p.stringOrNull('kind')),
        state: PurchaseState.of(p.stringOrNull('state')),
        category: p.stringOr('category'),
        reference: p.stringOr('original_reference'),
        currency: o.currency,
        grossCents: o.amountCents,
        receivedOn: DateTime.tryParse(p.stringOr('received_on')),
        legacy: p.boolOr('legacy', fallback: false),
      ),
    );
  }

  final PurchaseObligation obligation;
  final PurchaseSummary purchase;

  /// The day that settled it, on the list of the paid ones only.
  final DateTime? paidOn;
}

/// An offset to record: [amountCents] of a claim against one invoice of the
/// claimant. The same [requestId] with the same entries answers the original.
class ClaimOffset {
  const ClaimOffset({
    required this.obligationId,
    required this.invoiceId,
    required this.amountCents,
    required this.revision,
    required this.requestId,
    this.note = '',
  });

  final String obligationId;
  final String invoiceId;
  final int amountCents;
  final int revision;
  final String requestId;
  final String note;
}
