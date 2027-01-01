// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank statements as the server keeps them (`bank_statements`,
// `bank_statement_lines`): what was imported, and where each movement
// stands. A movement's status is the server's answer, never derived here:
// open (to match), review (it resembles a movement of another statement and
// a person decides), duplicate, recorded (its payment exists and settles no
// invoice yet), pending (its match awaits the validators), matched, or
// reconciled (money out, with the payment reported as made); #5136 payout (the
// arrival of a provider's payout) or set aside (it needs no match). Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'bank_allocation.dart';
import 'bank_expected.dart';
import 'bank_line_booked.dart';
import 'bank_line_pair.dart';
import 'bank_line_parts.dart';
import 'bank_line_targets.dart';
import 'bank_refund_part.dart';
import 'bank_statement.dart';
import 'bank_supplier_money.dart';
import 'bank_till_money.dart';

export 'bank_account_records.dart';
export 'bank_allocation.dart';
export 'bank_expected.dart';
export 'bank_line_booked.dart';
export 'bank_line_pair.dart';
export 'bank_line_parts.dart';
export 'bank_line_targets.dart';
export 'bank_recorded_payments.dart';
export 'bank_refund_part.dart';
export 'bank_statement_records.dart';
export 'bank_statement_store.dart';
export 'bank_supplier_money.dart';
export 'bank_till_cards.dart';
export 'bank_till_money.dart';

/// The private original could not be found or accessed. Storage intentionally
/// does not distinguish a missing object from a concealed permission refusal.
class BankOriginalUnavailable implements Exception {
  const BankOriginalUnavailable();
}

/// The permissions that read the bank statements (bank_statement_reader;
/// the owner always does).
const Set<String> bankStatementReaders = {'viewFinances', 'issueInvoices'};

/// The permission that imports and matches money in, and the one that
/// reconciles money out with a payment reported as made.
const String bankMatchPermission = 'issueInvoices';
const String bankReconcilePermission = 'recordOutgoingPayments';

/// #3913 — the lists a bank read leaves rows out of, counted per list
/// (`UnreadableRows`): a statement's lines, and a workspace's statements.
String bankLinesArea(String statementId) => 'bank_lines:$statementId';
String bankStatementsArea(String workspaceId) =>
    'bank_statements:$workspaceId';

/// #3913 — a report refused because the statement, or a movement of it, is
/// one this build could not read: a report never leaves a movement out.
class BankRowsUnreadable implements Exception {
  const BankRowsUnreadable();

  @override
  String toString() => 'BankRowsUnreadable';
}

/// Where one movement stands.
enum BankLineStatus {
  open,
  review,
  duplicate,
  recorded,
  pending,
  matched,
  reconciled,

  /// #5136 L6 -- money in that is the arrival of a provider's payout.
  payout,

  /// #5136 L8 -- set aside with a kind: it needs no match, and records nothing.
  setAside;

  /// The status [wire] names; null for one this build does not know
  /// (#3913): its row is left out of a list and counted, never read as a
  /// status it is not.
  static BankLineStatus? fromWire(String? wire) => wire == 'set_aside'
      ? setAside
      : values.where((s) => s != setAside && s.name == wire).firstOrNull;

  /// The name the server gives the status (`bank_line_status`).
  String get wire => this == setAside ? 'set_aside' : name;

  /// #5136 L6, L8 -- an end reopened with a reason (reopen_bank_line_v1).
  bool get isClosed => this == payout || this == setAside;

  /// Still waiting for a person on the bank's side: to match or to review.
  /// #5136 decision 7 -- a customer's payment with no invoice yet
  /// ([recorded]) waits in /invoices "To do", not here: the server's count
  /// (bank_statements_v1) and the Books tile leave it out the same way.
  bool get isOpen => this == open || this == review;
}

/// A payment reported as made that a movement out may reconcile: same
/// amount, same currency, still only reported.
@immutable
class OutgoingCandidate {
  const OutgoingCandidate({
    required this.id,
    required this.amountCents,
    required this.paidOn,
    required this.reference,
    required this.payee,
  });

  factory OutgoingCandidate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank');
    return OutgoingCandidate(
      id: r.string('id'),
      amountCents: r.integer('amount_cents'),
      paidOn: _day(r, 'paid_on'),
      reference: r.stringOr('reference'),
      payee: r.stringOr('payee'),
    );
  }

  final String id;
  final int amountCents;
  final DateTime paidOn;
  final String reference;
  final String payee;
}

/// One imported movement.
@immutable
class StoredBankLine implements StoredBankLineFacts {
  const StoredBankLine({
    required this.id,
    required this.position,
    required this.bookingDate,
    required this.valueDate,
    required this.amountCents,
    required this.currency,
    required this.status,
    this.transactionId = '',
    this.counterpartyName = '',
    this.counterpartyIban = '',
    this.reference = '',
    this.endToEndId = '',
    this.remittance = '',
    this.kind,
    this.invoiceId,
    this.invoiceNumber,
    this.outgoingCandidates = const [],
    this.paymentMemberId,
    this.paymentMemberName = '',
    this.billPayment = false,
    this.billCandidates = const [],
    this.payout,
    this.payoutCandidates = const [],
    this.setAside,
    this.declaredPayment,
    this.declaredCandidates = const [],
    this.refundCandidates = const [],
    this.remainingCents,
    this.payments = const [],
    this.lineBill,
    this.pairedLine,
    this.pairCandidates = const [],
    this.returnCandidates = const [],
    this.expectedCandidates = const [],
    this.allocations = const [],
    this.creditLeftCents,
    this.leftOnLineCents = 0,
    this.refund,
    this.supplierMoney = const BankSupplierMoney(),
    this.tillMoney = const BankTillMoney(),
    this.booked = const BankLineBooked(),
  });

  /// A row of `bank_statement_lines_v1`; null when its status is one this
  /// build does not know (#3913).
  static StoredBankLine? fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank');
    final status = BankLineStatus.fromWire(r.stringOrNull('status'));
    if (status == null) return null;
    return StoredBankLine(
      id: r.string('id'),
      position: r.integer('position'),
      bookingDate: _day(r, 'booking_date'),
      valueDate: _day(r, 'value_date'),
      amountCents: r.integer('amount_cents'),
      currency: r.string('currency'),
      status: status,
      transactionId: r.stringOr('transaction_id'),
      counterpartyName: r.stringOr('counterparty_name'),
      counterpartyIban: r.stringOr('counterparty_iban'),
      reference: r.stringOr('reference'),
      endToEndId: r.stringOr('end_to_end_id'),
      remittance: r.stringOr('remittance'),
      kind: BankLineKind.values.asNameMap()[r.stringOrNull('kind')],
      invoiceId: r.stringOrNull('invoice_id'),
      invoiceNumber: r.stringOrNull('invoice_number'),
      outgoingCandidates: [
        for (final c in r.list('outgoing_candidates'))
          OutgoingCandidate.fromJson(c),
      ],
      paymentMemberId: r.stringOrNull('payment_member_id'),
      paymentMemberName: r.stringOr('payment_member_name'),
      billPayment: r.boolOr('bill_payment', fallback: false),
      billCandidates: [
        for (final c in r.list('bill_candidates')) BillCandidate.fromJson(c),
      ],
      payout: switch (r.raw('payout')) {
        null => null,
        final p => PayoutCandidate.fromJson(p),
      },
      payoutCandidates: [
        for (final c in r.list('payout_candidates')) PayoutCandidate.fromJson(c),
      ],
      setAside: switch (r.raw('set_aside')) {
        null => null,
        final a => BankSetAside.fromJson(a),
      },
      declaredPayment: switch (r.raw('declared_payment')) {
        null => null,
        final p => DeclaredPayment.fromJson(p),
      },
      declaredCandidates: [
        for (final c in r.list('declared_candidates')) DeclaredPayment.fromJson(c),
      ],
      refundCandidates: [
        for (final c in r.list('refund_candidates')) RefundCandidate.fromJson(c),
      ],
      remainingCents: r.intOrNull('remaining_cents'),
      payments: [for (final p in r.list('payments')) BankLinePayment.fromJson(p)],
      lineBill: switch (r.raw('line_bill')) {
        null => null,
        final b => BankLineBill.fromJson(b),
      },
      pairedLine: switch (r.raw('paired_line')) {
        null => null,
        final p => BankPairLine.fromJson(p),
      },
      pairCandidates: [for (final c in r.list('pair_candidates')) BankPairLine.fromJson(c)],
      returnCandidates: [for (final c in r.list('return_candidates')) BankPairLine.fromJson(c)],
      expectedCandidates: [for (final c in r.list('expected_candidates')) ?ExpectedOccurrence.fromJson(c)],
      allocations: [for (final a in r.list('allocations')) BankAllocation.fromJson(a)],
      creditLeftCents: r.intOrNull('credit_left_cents'),
      leftOnLineCents: r.intOrNull('left_on_line_cents') ?? 0,
      refund: BankRefundPart.fromJson(r.raw('refund')),
      supplierMoney: BankSupplierMoney.fromJson(r),
      tillMoney: BankTillMoney.fromJson(r),
      booked: BankLineBooked.fromJson(r),
    );
  }

  @override
  final String id;
  final int position;
  @override
  final DateTime bookingDate;
  final DateTime valueDate;

  /// Minor units: positive money in, negative money out.
  final int amountCents;
  @override
  final String currency;
  final BankLineStatus status;
  final String transactionId;
  @override
  final String counterpartyName;
  final String counterpartyIban;
  @override
  final String reference;
  @override
  final String endToEndId;
  @override
  final String remittance;

  /// #5205 -- what the bank's label named the movement at its import; null
  /// for a line imported before 1209, or of a name this build does not know.
  final BankLineKind? kind;

  /// The invoice the movement was confirmed against (kept when the
  /// validators rejected the match: the payment stays recorded).
  final String? invoiceId;
  final String? invoiceNumber;
  final List<OutgoingCandidate> outgoingCandidates;

  /// #5136 L3 -- the member whose payment a line that names no invoice is
  /// (null when it is nobody's payment), and their name.
  final String? paymentMemberId;
  final String paymentMemberName;

  /// #5136 L5 -- the payment a reconciled movement out names pays a
  /// supplier's bill: its undo may reverse that payment too.
  final bool billPayment;

  /// #5136 L5 -- the open bills of the movement's currency it could pay,
  /// for a person who may pay them.
  final List<BillCandidate> billCandidates;

  /// #5136 L6 -- the payout whose arrival the movement is, and the payouts
  /// money in still open could be the arrival of (for a person who may say so).
  final PayoutCandidate? payout;
  final List<PayoutCandidate> payoutCandidates;

  /// #5136 L8 -- the kind and note of a movement set aside.
  final BankSetAside? setAside;

  /// BK1 (#5213) -- the payment a customer declared that money in is attached
  /// to, and the declared payments money in still open could be (for a person
  /// who may attach them).
  final DeclaredPayment? declaredPayment;
  final List<DeclaredPayment> declaredCandidates;

  /// BK1 (#5204) -- the refunded credit notes money out still open could have
  /// paid back (for a person who may reconcile it).
  final List<RefundCandidate> refundCandidates;

  /// The part of the credit note [invoiceNumber] that this movement out paid
  /// back; null on every other line and from a server that tells none.
  final BankRefundPart? refund;

  /// #5202 -- what is left of a movement out to map; null from a server
  /// before 1208, which maps a movement whole.
  final int? remainingCents;

  /// #5202 -- the payments out a movement out carries, first one first.
  final List<BankLinePayment> payments;

  /// #5201 -- the supplier's bill recorded from this debit, while it lives.
  final BankLineBill? lineBill;

  /// #5285 -- the line of another own account a transfer joins this one to,
  /// and the lines that could be its other side (for a person who may decide
  /// both sides); empty from a server before 1219.
  final BankPairLine? pairedLine;
  final List<BankPairLine> pairCandidates;

  /// #5286 -- for money in still open, the payments out of its account it could
  /// bring back, the nearest day first (for a person who may undo them); empty
  /// from a server before 1220.
  final List<BankPairLine> returnCandidates;

  /// #5203 -- for money out still open, what a contract expects it could be (for a person who may match a bill to
  /// it); empty from a server before 1227.
  final List<ExpectedOccurrence> expectedCandidates;

  /// The invoices money in paid, in the order it paid them; empty from a server before 1281.
  final List<BankAllocation> allocations;

  /// What of money in is still credit; null for money out and from a server before 1281.
  final int? creditLeftCents;

  /// What of money in is nobody's yet: free on the movement for any customer. 0 when the server does not say.
  final int leftOnLineCents;

  /// What the movement has to do with a supplier's money: refunds, credits, bills that wait.
  final BankSupplierMoney supplierMoney;

  /// What the movement has to do with the cash of the tills: deposits carried, deposits that could be it.
  final BankTillMoney tillMoney;

  /// The costs and the income booked from the movement, and why it waits.
  final BankLineBooked booked;

  bool get isMoneyIn => amountCents > 0;

  /// What the invoices took of money in, together.
  int get allocatedCents => allocations.fold(0, (sum, a) => sum + a.amountCents);

  /// How many invoices money in paid: one paid twice, by the payment and by its credit, counts once.
  int get allocatedInvoices => {for (final a in allocations) a.invoiceId}.length;

  /// What of money in is neither on an invoice listed, nor credit any more, nor free on the movement: deducted on a
  /// later monthly invoice, or moved to another customer.
  int get spentElsewhereCents =>
      creditLeftCents == null ? 0 : amountCents - booked.takenCents - allocatedCents - creditLeftCents! - leftOnLineCents;

  /// What cash of the tills and an income left of money in that carries a deposit.
  int get leftBesideTillCents => amountCents - tillMoney.depositedCents - booked.takenCents;

  /// Whether somebody still has to decide on it, as the statements count: it is open or to review, or part of it is
  /// free after it was spread over several customers.
  bool get isToDo => status.isOpen || leftOnLineCents > 0;

  /// Whether several customers share money in: parts of more than one, or something nobody has yet beside a part.
  bool get isSpread =>
      allocations.isNotEmpty && (leftOnLineCents > 0 || {for (final a in allocations) ?a.memberId}.length > 1);

  /// #5202 -- what is left of a movement out to map: all of it while it is
  /// open and nothing once reconciled, unless the server says otherwise.
  @override
  int get leftCents => isMoneyIn
      ? 0
      : remainingCents ?? (status == BankLineStatus.reconciled ? 0 : -amountCents);

  /// #5202 -- money out that carries payments and still has something left.
  bool get isPartlyMapped => !isMoneyIn && status == BankLineStatus.open && payments.isNotEmpty && leftCents > 0;

  /// BK1 (#5204) -- money out that paid back the refund of the credit note
  /// [invoiceNumber]; its undo reopens it.
  bool get isRefund => !isMoneyIn && invoiceId != null && status == BankLineStatus.reconciled;

  /// This movement with its decision changed (the Demo keeps its lines so).
  StoredBankLine copyWith({
    BankLineStatus? status,
    String? invoiceId,
    String? invoiceNumber,
    bool clearInvoice = false,
    List<OutgoingCandidate>? outgoingCandidates,
    String? paymentMemberId,
    String? paymentMemberName,
    bool clearPayment = false,
    bool? billPayment,
    List<BillCandidate>? billCandidates,
    List<PayoutCandidate>? payoutCandidates,
    ({PayoutCandidate? payout, BankSetAside? setAside})? end,
    ({DeclaredPayment? payment})? declared,
    List<DeclaredPayment>? declaredCandidates,
    List<RefundCandidate>? refundCandidates,
    ({int? remaining, List<BankLinePayment> payments})? parts,
    ({BankLineBill? bill})? bill,
    ({BankPairLine? line})? pair,
    List<BankPairLine>? pairCandidates,
    List<BankPairLine>? returnCandidates,
    List<ExpectedOccurrence>? expectedCandidates,
    ({List<BankAllocation> parts, int? creditLeft, int leftOnLine})? allocated,
    ({BankRefundPart? part})? refunded,
    BankSupplierMoney? supplierMoney,
    BankTillMoney? tillMoney,
    BankLineBooked? booked,
  }) => StoredBankLine(
    id: id,
    position: position,
    bookingDate: bookingDate,
    valueDate: valueDate,
    amountCents: amountCents,
    currency: currency,
    status: status ?? this.status,
    transactionId: transactionId,
    counterpartyName: counterpartyName,
    counterpartyIban: counterpartyIban,
    reference: reference,
    endToEndId: endToEndId,
    remittance: remittance,
    kind: kind,
    invoiceId: clearInvoice ? null : invoiceId ?? this.invoiceId,
    invoiceNumber: clearInvoice ? null : invoiceNumber ?? this.invoiceNumber,
    outgoingCandidates: outgoingCandidates ?? this.outgoingCandidates,
    paymentMemberId: clearPayment ? null : paymentMemberId ?? this.paymentMemberId,
    paymentMemberName: clearPayment ? '' : paymentMemberName ?? this.paymentMemberName,
    billPayment: billPayment ?? this.billPayment,
    billCandidates: billCandidates ?? this.billCandidates,
    payout: end == null ? payout : end.payout,
    payoutCandidates: payoutCandidates ?? this.payoutCandidates,
    setAside: end == null ? setAside : end.setAside,
    declaredPayment: declared == null ? declaredPayment : declared.payment,
    declaredCandidates: declaredCandidates ?? this.declaredCandidates,
    refundCandidates: refundCandidates ?? this.refundCandidates,
    remainingCents: parts == null ? remainingCents : parts.remaining,
    payments: parts == null ? payments : parts.payments,
    lineBill: bill == null ? lineBill : bill.bill,
    pairedLine: pair == null ? pairedLine : pair.line,
    pairCandidates: pairCandidates ?? this.pairCandidates,
    returnCandidates: returnCandidates ?? this.returnCandidates,
    expectedCandidates: expectedCandidates ?? this.expectedCandidates,
    allocations: allocated == null ? allocations : allocated.parts,
    creditLeftCents: allocated == null ? creditLeftCents : allocated.creditLeft,
    leftOnLineCents: allocated == null ? leftOnLineCents : allocated.leftOnLine,
    refund: refunded == null ? refund : refunded.part,
    supplierMoney: supplierMoney ?? this.supplierMoney,
    tillMoney: tillMoney ?? this.tillMoney,
    booked: booked ?? this.booked,
  );

  /// #5136 L3 -- a customer's payment with no invoice yet: it waits in
  /// /invoices "To do".
  bool get isCustomerPayment =>
      status == BankLineStatus.recorded && invoiceId == null && paymentMemberId != null;
}

/// A calendar day of the wire (`YYYY-MM-DD`) at UTC midnight.
DateTime _day(JsonReader r, String key) {
  final d = r.dateTime(key);
  return DateTime.utc(d.year, d.month, d.day);
}
