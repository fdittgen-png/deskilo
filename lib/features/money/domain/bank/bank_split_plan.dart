// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a movement in is spread over invoices before it is confirmed: the parts
// a person chose and the equation the review prints from them.
import 'dart:math' as math;

import 'package:meta/meta.dart';

import 'bank_match.dart';
import 'bank_records.dart';

/// Why an invoice cannot join a plan.
enum BankPlanRefusal { alreadyChosen, otherCurrency, otherCustomer }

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
  const BankSplitPlan({required this.currency, required this.freeCents, this.parts = const []});

  /// The empty plan of [line]: all of an open movement is free, and what is
  /// still credit of one that already pays invoices.
  factory BankSplitPlan.of(StoredBankLine line) => BankSplitPlan(
    currency: line.currency,
    freeCents: line.status == BankLineStatus.open
        ? line.amountCents
        : line.creditLeftCents ?? line.amountCents - line.allocatedCents,
  );

  final String currency;

  /// What the movement can still pay.
  final int freeCents;

  /// The chosen invoices, in the order in which they were chosen.
  final List<BankPlanPart> parts;

  int get appliedCents => parts.fold(0, (sum, p) => sum + p.appliedCents);

  /// What stays as credit of the customer; below zero when the parts take more than is free.
  int get unallocatedCents => freeCents - appliedCents;

  bool get exceedsFree => unallocatedCents < 0;

  /// Whether the plan can be sent: it has a part, and every amount is right.
  bool get isReady => parts.isNotEmpty && !exceedsFree && parts.every((p) => p.error == null);

  /// The customers of the parts, by id.
  Set<String> get customerIds => {for (final p in parts) p.customerId};

  /// The parts as the command sends them.
  List<BankSplitPart> get splitParts => [for (final p in parts) p.asSplitPart];

  /// Why [invoice] cannot join; null when it can.
  BankPlanRefusal? refusalOf(OpenInvoice invoice) {
    if (parts.any((p) => p.invoiceId == invoice.id)) return BankPlanRefusal.alreadyChosen;
    if (invoice.currency != currency) return BankPlanRefusal.otherCurrency;
    // one plan pays one customer today; a payout with several lifts this line alone
    if (parts.any((p) => p.customerId != invoice.memberId)) return BankPlanRefusal.otherCustomer;
    return null;
  }

  /// This plan with [invoice], taking [amountCents] or, when none is given, as
  /// much as it owes and the movement still has. The same plan when
  /// [refusalOf] names a reason.
  BankSplitPlan add(OpenInvoice invoice, {int? amountCents}) {
    if (refusalOf(invoice) != null) return this;
    final amount = amountCents ?? math.max(0, math.min(invoice.dueCents, unallocatedCents));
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

  /// This plan without its parts: another customer starts from nothing.
  BankSplitPlan cleared() => _with(const []);

  BankSplitPlan _with(List<BankPlanPart> next) =>
      BankSplitPlan(currency: currency, freeCents: freeCents, parts: List.unmodifiable(next));
}
