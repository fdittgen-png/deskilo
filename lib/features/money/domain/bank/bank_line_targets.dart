// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 L5 -- the open bills a movement out could pay, as the server lists
// them for the person who may pay them (bank_statement_lines_v1): an
// approved supplier's bill of the movement's currency of which at least
// the movement remains. One of them is suggested, with its reason, when the
// line names that supplier and pays exactly what remains; a person always
// confirms. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../../core/text/collation.dart';

/// An open supplier's bill a movement out may pay.
@immutable
class BillCandidate {
  const BillCandidate({
    required this.obligationId,
    required this.revision,
    required this.supplier,
    required this.amountCents,
    required this.remainingCents,
    this.reference = '',
    this.dueOn,
    this.ibanMatches = false,
    this.creditedCents = 0,
  });

  factory BillCandidate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank bill');
    final day = r.dateTimeOrNull('due_on');
    return BillCandidate(
      obligationId: r.string('id'),
      revision: r.integer('revision'),
      supplier: r.stringOr('supplier'),
      reference: r.stringOr('reference'),
      dueOn: day == null ? null : DateTime.utc(day.year, day.month, day.day),
      amountCents: r.integer('amount_cents'),
      remainingCents: r.integer('remaining_cents'),
      ibanMatches: r.boolOr('iban_matches', fallback: false),
      creditedCents: r.intOrNull('credited_cents') ?? 0,
    );
  }

  /// The payable of the bill (purchase_obligations.id).
  final String obligationId;

  /// The payable's revision, which the payment names (a stale one is refused).
  final int revision;
  final String supplier;

  /// The supplier's own number of the bill.
  final String reference;
  final DateTime? dueOn;
  final int amountCents;
  final int remainingCents;

  /// The supplier's current IBAN is the one the movement went to.
  final bool ibanMatches;

  /// What credit notes took off the bill and the supplier owes again when the movement pays it all the same; 0 for a bill
  /// that is paid as it stands.
  final int creditedCents;

  /// The most a movement can pay of it.
  int get payableCents => remainingCents + creditedCents;

  /// This bill with its supplier called [name].
  BillCandidate called(String name) => BillCandidate(
    obligationId: obligationId,
    revision: revision,
    supplier: name,
    reference: reference,
    dueOn: dueOn,
    amountCents: amountCents,
    remainingCents: remainingCents,
    ibanMatches: ibanMatches,
    creditedCents: creditedCents,
  );
}

/// Why a bill is suggested for a movement out.
enum BillMatchBasis { iban, name }

/// The bill suggested for a movement of [amountCents] (negative) to
/// [counterpartyName], with why: the only one of [bills] that pays exactly
/// what remains and whose supplier is the one the line names, by its IBAN
/// first, else by its name. Null when none or several fit: the person picks.
({BillCandidate bill, BillMatchBasis basis})? suggestedBill(
  List<BillCandidate> bills, {
  required int amountCents,
  required String counterpartyName,
}) {
  final exact = [for (final b in bills) if (b.remainingCents == -amountCents) b];
  final byIban = [for (final b in exact) if (b.ibanMatches) b];
  if (byIban.length == 1) return (bill: byIban.single, basis: BillMatchBasis.iban);
  if (byIban.length > 1) return null;
  final name = foldForSearch(counterpartyName.trim());
  if (name.isEmpty) return null;
  final byName = [
    for (final b in exact)
      if (b.supplier.trim().isNotEmpty && foldForSearch(b.supplier.trim()) == name) b,
  ];
  return byName.length == 1 ? (bill: byName.single, basis: BillMatchBasis.name) : null;
}

/// #5136 L6 -- a provider's payout money in may be the arrival of, as the
/// server lists it for the person who may say so: of the movement's currency
/// and exact amount, not failed, arrived by no other movement. Also the
/// payout a movement already names.
@immutable
class PayoutCandidate {
  const PayoutCandidate({
    required this.id,
    required this.provider,
    required this.reference,
    required this.amountCents,
    this.arrivalDate,
  });

  factory PayoutCandidate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank payout');
    final day = r.dateTimeOrNull('arrival_date');
    return PayoutCandidate(
      id: r.string('id'),
      provider: r.stringOr('provider'),
      reference: r.stringOr('reference'),
      amountCents: r.integer('amount_cents'),
      arrivalDate: day == null ? null : DateTime.utc(day.year, day.month, day.day),
    );
  }

  /// provider_payouts.id.
  final String id;

  /// The provider's wire name (stripe, paypal, mollie).
  final String provider;

  /// The provider's own id of the payout.
  final String reference;
  final int amountCents;

  /// The day the provider said it arrives; null when it did not say.
  final DateTime? arrivalDate;
}

/// The payout suggested for money in that arrived on [valueDate]: the only
/// one of [payouts] (already of its amount and currency) whose arrival day is
/// within [windowDays] of it. Null when none or several: the person picks.
PayoutCandidate? suggestedPayout(
  List<PayoutCandidate> payouts, {
  required DateTime valueDate,
  required int windowDays,
}) {
  final near = [
    for (final p in payouts)
      if (p.arrivalDate case final day? when day.difference(valueDate).inDays.abs() <= windowDays) p,
  ];
  return near.length == 1 ? near.single : null;
}

/// #5136 L8 -- what a movement set aside is (decision 6 of #5136): it needs
/// no match. Set aside records no expense and balances no transfer.
enum BankSetAsideKind {
  bankFee('bank_fee'),
  tax('tax'),
  ownTransfer('own_transfer'),
  private('private'),
  other('other'),

  /// #5286 -- one of a payment out and the money that brought it back: set by the return alone, never chosen.
  returned('returned'),

  /// Not set aside at all: the movement stays open and waits, with its note.
  toClarify('to_clarify');

  const BankSetAsideKind(this.wire);

  final String wire;

  /// The kinds a person chooses: [returned] comes from a return, and a [bankFee] is booked as a cost.
  static const chosen = [toClarify, private, ownTransfer, tax, other];

  /// The kind [wire] names; [other] for one this build does not know.
  static BankSetAsideKind fromWire(String? wire) =>
      values.where((k) => k.wire == wire).firstOrNull ?? other;
}

/// #5136 L8 -- the kind and the note of a movement set aside.
@immutable
class BankSetAside {
  const BankSetAside({required this.kind, this.note = ''});

  factory BankSetAside.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank set aside');
    return BankSetAside(kind: BankSetAsideKind.fromWire(r.stringOrNull('kind')), note: r.stringOr('note'));
  }

  final BankSetAsideKind kind;
  final String note;
}

/// The longest note of a movement set aside (`bank_line_closures.note`).
const int bankSetAsideNoteWidth = 300;

/// BK1 (#5213) -- a payment a customer declared and the business confirmed,
/// as the server lists it for the person who may attach money in to it: of
/// the movement's exact amount in the business's currency, held by no other
/// movement. Also the declared payment a movement is attached to. Attaching
/// records nothing new: the payment already settled the invoices it names.
@immutable
class DeclaredPayment {
  const DeclaredPayment({
    required this.id,
    required this.memberId,
    required this.payer,
    required this.amountCents,
    this.paidOn,
    this.invoiceNumbers = const [],
  });

  factory DeclaredPayment.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank declared payment');
    final day = r.dateTimeOrNull('paid_on');
    return DeclaredPayment(
      id: r.string('id'),
      memberId: r.stringOr('member_id'),
      payer: r.stringOr('payer'),
      amountCents: r.integer('amount_cents'),
      paidOn: day == null ? null : DateTime.utc(day.year, day.month, day.day),
      invoiceNumbers: [
        for (final n in r.list('invoice_numbers'))
          if (n is String) n,
      ],
    );
  }

  /// This payment with its customer shown as [payer].
  DeclaredPayment withPayer(String payer) => DeclaredPayment(
    id: id,
    memberId: memberId,
    payer: payer,
    amountCents: amountCents,
    paidOn: paidOn,
    invoiceNumbers: invoiceNumbers,
  );

  /// The payment's credit (ledger_entries.id).
  final String id;
  final String memberId;

  /// The customer's name; empty when the server could not name them.
  final String payer;
  final int amountCents;

  /// The day the customer said they paid.
  final DateTime? paidOn;

  /// The invoices the payment settled, in their order.
  final List<String> invoiceNumbers;
}

/// A refund of the amount of a movement out, in its currency, that no movement
/// paid back yet, as the server lists it for the person who may reconcile the
/// movement: one recorded part of a credit note, or the whole of one that was
/// paid back before parts were recorded.
@immutable
class RefundCandidate {
  const RefundCandidate({
    required this.invoiceId,
    required this.number,
    required this.customer,
    required this.amountCents,
    this.refundedOn,
    this.refundId,
    this.leftCents,
  });

  factory RefundCandidate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'bank refund');
    final day = r.dateTimeOrNull('refunded_on');
    return RefundCandidate(
      invoiceId: r.string('id'),
      number: r.stringOr('number'),
      customer: r.stringOr('customer'),
      amountCents: r.integer('amount_cents'),
      refundedOn: day == null ? null : DateTime.utc(day.year, day.month, day.day),
      refundId: r.stringOrNull('refund_id'),
      leftCents: r.intOrNull('left_cents'),
    );
  }

  /// This refund with its customer shown as [customer].
  RefundCandidate withCustomer(String customer) => RefundCandidate(
    invoiceId: invoiceId,
    number: number,
    customer: customer,
    amountCents: amountCents,
    refundedOn: refundedOn,
    refundId: refundId,
    leftCents: leftCents,
  );

  /// The recorded part (credit_note_refunds.id); null for a refund that was
  /// recorded without one. Two parts of one credit note can have one amount,
  /// so a list tells its rows apart by this and [invoiceId] together.
  final String? refundId;

  /// What stays to pay back on the credit note; null where no part is known.
  final int? leftCents;

  /// The credit note (invoices.id).
  final String invoiceId;
  final String number;
  final String customer;

  /// What was paid back, positive.
  final int amountCents;

  /// The day the refund was recorded.
  final DateTime? refundedOn;
}
