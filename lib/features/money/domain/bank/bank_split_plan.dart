// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a movement in is spread over invoices before it is confirmed: the parts
// a person chose and the equation the review prints from them.
import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'bank_match.dart';
import 'bank_records.dart';

/// Why an invoice cannot join a plan.
enum BankPlanRefusal { alreadyChosen, otherCurrency }

/// What is wrong with the amount of one part.
enum BankPartError { notPositive, aboveDue }

/// One invoice of a plan with the amount it takes.
@immutable
class BankPlanPart {
  const BankPlanPart({
    required this.invoiceId,
    required this.number,
    required this.customerId,
    required this.customerName,
    required this.currency,
    required this.openCents,
    required this.appliedCents,
  });

  /// [invoice] with [appliedCents] of the movement.
  BankPlanPart.of(OpenInvoice invoice, this.appliedCents)
    : invoiceId = invoice.id,
      number = invoice.number,
      customerId = invoice.memberId,
      customerName = invoice.memberName,
      currency = invoice.currency,
      openCents = invoice.dueCents;

  final String invoiceId;
  final String number;

  /// The customer stands on the part: one payout of a card provider can hold
  /// the money of several.
  final String customerId;
  final String customerName;
  final String currency;

  /// What was due when the person chose the invoice; the server refuses the
  /// plan when it has changed since.
  final int openCents;

  /// What this part takes of the movement.
  final int appliedCents;

  /// What the invoice still owes afterwards; below zero when too much is typed.
  int get stillDueCents => openCents - appliedCents;

  /// What is wrong with the amount; null when it can be sent.
  BankPartError? get error => appliedCents <= 0
      ? BankPartError.notPositive
      : appliedCents > openCents
      ? BankPartError.aboveDue
      : null;

  /// The part as the command sends it.
  BankSplitPart get asSplitPart => (invoiceId: invoiceId, amountCents: appliedCents, dueCents: openCents);

  /// This part with another amount.
  BankPlanPart withAmount(int cents) => BankPlanPart(
    invoiceId: invoiceId,
    number: number,
    customerId: customerId,
    customerName: customerName,
    currency: currency,
    openCents: openCents,
    appliedCents: cents,
  );
}

/// The parts chosen for one movement in, and what is left of it. A plan never
/// throws: a wrong amount stays as it was typed and is told by its error.
@immutable
class BankSplitPlan {
  const BankSplitPlan({
    required this.currency,
    required this.freeCents,
    this.parts = const [],
    this.isSpread = false,
    this.ownerId,
    this.takesFee = false,
  });

  /// The empty plan of [line]: all of an open movement is free, what several
  /// customers left over of one spread between them, and what is still credit
  /// of one that is the payment of one customer.
  factory BankSplitPlan.of(StoredBankLine line) {
    // A fee the bank kept raises what the invoices may take.
    if (line.status == BankLineStatus.open) {
      return BankSplitPlan(currency: line.currency, freeCents: line.amountCents - line.booked.takenCents);
    }
    // A fee booked beside the payment of one customer: that customer's credit pays together with what the fee gave.
    final owner = line.paymentMemberId ?? line.allocations.firstOrNull?.memberId;
    if (line.leftOnLineCents > 0 && line.booked.feeCents > 0 && (line.creditLeftCents ?? 0) > 0 && owner != null) {
      return BankSplitPlan(
        currency: line.currency,
        freeCents: line.leftOnLineCents + line.creditLeftCents!,
        isSpread: true,
        ownerId: owner,
      );
    }
    if (line.leftOnLineCents > 0) {
      return BankSplitPlan(currency: line.currency, freeCents: line.leftOnLineCents, isSpread: true);
    }
    return BankSplitPlan(
      currency: line.currency,
      freeCents: line.creditLeftCents ?? line.amountCents - line.allocatedCents,
      ownerId: owner,
    );
  }

  final String currency;

  /// What the movement can still pay.
  final int freeCents;

  /// The chosen invoices, in the order in which they were chosen.
  final List<BankPlanPart> parts;

  /// The movement was given to several customers before: what is left of it is nobody's credit.
  final bool isSpread;

  /// The customer whose payment the whole movement already is; null while it is open or spread, or when the server does
  /// not say.
  final String? ownerId;

  /// The person said that the bank kept the difference as a fee: the invoices may take that much more.
  final bool takesFee;

  int get appliedCents => parts.fold(0, (sum, p) => sum + p.appliedCents);

  /// What stays as credit of the customer, or free on the movement ([restStaysFree]); below zero when the parts take more than is free.
  int get unallocatedCents => freeCents + feeCents - appliedCents;

  /// The fee the plan books: exactly what its parts take more than is free, and nothing while [takesFee] is off.
  int get feeCents => takesFee ? math.max(0, appliedCents - freeCents) : 0;

  /// The fee that can be offered: what the chosen invoices owe together more than is free.
  int get offeredFeeCents => math.max(0, parts.fold(0, (sum, p) => sum + p.openCents) - freeCents);

  /// This plan with the fee, which pays every invoice whole, or without it: the invoices share what is free, in the
  /// order in which they were chosen.
  BankSplitPlan withFee({required bool taken}) {
    var left = freeCents;
    int share(BankPlanPart p) {
      final cents = math.max(0, math.min(p.openCents, left));
      left -= cents;
      return cents;
    }

    return _with([for (final p in parts) p.withAmount(taken ? p.openCents : share(p))], takesFee: taken);
  }

  bool get exceedsFree => unallocatedCents < 0;

  /// Whether the parts are of several customers, or the movement has some already.
  bool get hasSeveralCustomers => isSpread || customerIds.length > 1;

  /// Whether what no invoice takes stays free on the movement: with several customers it is the credit of none.
  bool get restStaysFree => hasSeveralCustomers && unallocatedCents > 0;

  /// Whether a part is of another customer than the one whose payment the movement is.
  bool get isOfAnother => ownerId != null && customerIds.any((id) => id != ownerId);

  /// The parts by customer, each customer where their first invoice was chosen.
  List<BankPlanPart> get byCustomer => [
    for (final id in customerIds)
      for (final p in parts)
        if (p.customerId == id) p,
  ];

  /// Whether the plan can be sent: it has a part, every amount is right, and the movement is not the payment of
  /// somebody else.
  bool get isReady => parts.isNotEmpty && !exceedsFree && !isOfAnother && parts.every((p) => p.error == null);

  /// The customers of the parts, by id.
  Set<String> get customerIds => {for (final p in parts) p.customerId};

  /// The parts as the command sends them.
  List<BankSplitPart> get splitParts => [for (final p in parts) p.asSplitPart];

  /// Why [invoice] cannot join; null when it can.
  BankPlanRefusal? refusalOf(OpenInvoice invoice) {
    if (parts.any((p) => p.invoiceId == invoice.id)) return BankPlanRefusal.alreadyChosen;
    return invoice.currency == currency ? null : BankPlanRefusal.otherCurrency;
  }

  /// This plan with [invoice], taking [amountCents] or, when none is given, as
  /// much as it owes and the movement still has. The same plan when
  /// [refusalOf] names a reason.
  BankSplitPlan add(OpenInvoice invoice, {int? amountCents}) {
    if (refusalOf(invoice) != null) return this;
    final amount = amountCents ?? (takesFee ? invoice.dueCents : math.max(0, math.min(invoice.dueCents, unallocatedCents)));
    return _with([...parts, BankPlanPart.of(invoice, amount)]);
  }

  /// This plan without the invoice [invoiceId]; the other amounts stay.
  BankSplitPlan remove(String invoiceId) => _with([
    for (final p in parts)
      if (p.invoiceId != invoiceId) p,
  ]);

  /// This plan with [cents] for the invoice [invoiceId], kept even when it is too much.
  BankSplitPlan withAmount(String invoiceId, int cents) => _with([
    for (final p in parts)
      if (p.invoiceId == invoiceId) p.withAmount(cents) else p,
  ]);

  /// This plan on [line], the movement read again: the same invoices with the same amounts over what is free now.
  BankSplitPlan on(StoredBankLine line) => BankSplitPlan.of(line)._with(parts);

  /// This plan without its parts: another customer starts from nothing.
  BankSplitPlan cleared() => _with(const []);

  /// This plan with [next] as its parts; the fee goes with the difference it explains.
  BankSplitPlan _with(List<BankPlanPart> next, {bool? takesFee}) => BankSplitPlan(
    currency: currency,
    freeCents: freeCents,
    parts: List.unmodifiable(next),
    isSpread: isSpread,
    ownerId: ownerId,
    takesFee: (takesFee ?? this.takesFee) && next.fold(0, (sum, p) => sum + p.appliedCents) > freeCents,
  );
}
