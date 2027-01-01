// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 — the owner's invoicing reads its invoices as [Receivable]s:
// each issued invoice with its match, its reminders and the dunning rules,
// through the same journey the invoice page draws, so a status here and a
// status there cannot disagree. A source folded into a settlement says where
// it went; a credit note is a refund the business owes (or has paid out).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../../core/parties/joined_records.dart';
import '../../application/receivables.dart';
import '../../domain/dunning.dart';
import '../../domain/einvoice_gateway.dart';
import '../../domain/invoiced_months.dart';
import '../invoice_journey.dart';
import '../invoice_status.dart';

/// What the payment events say about one invoice: the journey's facts and
/// the customer's own declaration ([journeyFactsOf], [declarationOf]).
typedef InvoiceEventFacts = ({
  InvoiceJourneyFacts journey,
  ({String eventId, DateTime paidOn, int amountCents})? declaration,
});

/// Reads invoices as receivables with what the screen has loaded: their
/// [matches], the [reminders] sent, the dunning [rules], the instant [now],
/// the business's calendar day of an instant ([dayOf]), the facts the
/// payment events give for an invoice ([eventFactsOf]), the e-invoice
/// [transmissions], the invoices [held] from reminders and whether a
/// settled source [fold]s under its settlement (#831, `settlementFold`).
class ReceivablesReader {
  const ReceivablesReader({
    required this.matches,
    required this.reminders,
    required this.rules,
    required this.now,
    required this.dayOf,
    this.eventFactsOf,
    this.transmissions = const {},
    this.held = const {},
    this.payBackWaits,
    this.mayDecide,
    this.fold = true,
    this.joined = JoinedRecords.none,
  });

  /// The joined records: an invoice of one counts with the record that stays.
  final JoinedRecords joined;

  final Map<String, InvoiceMatch> matches;
  final Map<String, ({int count, DateTime last})> reminders;
  final DunningRules rules;
  final DateTime now;
  final DateTime Function(DateTime instant) dayOf;
  final InvoiceEventFacts Function(Invoice invoice, InvoiceMatch? match)?
  eventFactsOf;
  final Map<String, InvoiceTransmission> transmissions;

  /// The invoices whose reminders are on hold (`dunningHoldsProvider`).
  final Set<String> held;

  /// Whether a payout of a credit note, by its id, waits for a second person;
  /// null: only its match tells.
  final bool Function(String noteId)? payBackWaits;

  /// Whether the person reading may decide the waiting payment of an event, by
  /// its id, now; null: whoever reads is not asked for, and it counts as
  /// declared for everybody.
  final bool Function(String eventId)? mayDecide;

  /// Whether a source regrouped into a settlement reads as regrouped; with
  /// the flag off it stays a receivable of its own.
  final bool fold;

  /// The receivables of [invoices] (every issued document of the workspace).
  List<Receivable> read(Iterable<Invoice> invoices) {
    final numbers = {for (final i in invoices) i.id: i.number};
    final months = {for (final i in countedInvoices(invoices)) i.id: countedMonthOf(i, wall: dayOf)};
    return [
      for (final invoice in invoices)
        // an invoice of nothing asks nothing of anybody; a credit note of zero still tells what was given back
        if (invoice.totalCents != 0 || invoice.isCreditNote) _receivableOf(invoice, numbers, months[invoice.id], invoices),
    ];
  }

  Receivable _receivableOf(
    Invoice invoice,
    Map<String, String> numbers,
    String? countedMonth,
    Iterable<Invoice> all,
  ) {
    final match = matches[invoice.id];
    final facts = eventFactsOf?.call(invoice, match);
    final journey = InvoiceJourney.of(
      invoice: invoice,
      match: match,
      reminder: reminderOnDay(reminders[invoice.id], dayOf),
      rules: rules,
      at: (now: now, today: dayOf(now)),
      // #4892 — what the invoice's credit notes took off is not owed.
      facts: withCredits(facts?.journey ?? noJourneyFacts, all, matches),
    );
    final balance = invoiceBalanceOf(invoice, match, all: all, matches: matches);
    final folded = fold && invoice.isFolded;
    final stage = folded
        ? ReceivableStage.regrouped
        : _stageOf(journey.lifecycle, credit: invoice.isCreditNote);
    final owed = stage == ReceivableStage.paid ? 0 : journey.remainingCents;
    // The payment's own step, in the journey's words (invoice_journey.dart).
    final move = journey.move;
    final waiting = move == InvoiceMove.adminConfirmsPayment;
    final waitingPayment = waiting ? facts?.declaration : null;
    // "Check your bank, then confirm" is said only to who may confirm it: for
    // everybody else the same payment waits for a second approval.
    final declared =
        waiting && (mayDecide == null || waitingPayment != null && mayDecide!(waitingPayment.eventId));
    final declaration = declared ? waitingPayment : null;
    return Receivable(
      invoiceId: invoice.id,
      customerId: joined.keptOf(invoice.memberId),
      customerName: invoice.memberName,
      number: invoice.number,
      currency: invoice.currency,
      totalMinor: invoice.totalCents,
      creditsInvoice: invoice.creditOfInvoiceId != null,
      countedMonth: countedMonth,
      openMinor: owed.abs(),
      issuedOn: dayOf(invoice.issuedAt),
      // a calendar day already: no clock may move it
      dueOn: DateTime(journey.dueOn.year, journey.dueOn.month, journey.dueOn.day),
      dueDateSet: invoice.dueOn != null,
      stage: stage,
      paymentDeclared: declared,
      declaredEventId: declaration?.eventId,
      declaredOn: declaration == null ? null : dayOf(declaration.paidOn),
      awaitingCustomerConfirmation: move == InvoiceMove.memberConfirmsPayment,
      amountUnknown: journey.lifecycle == InvoiceLifecycle.unverified,
      paidMinor: balance.paidCents,
      creditedMinor: balance.creditedCents,
      paymentToMatch: move == InvoiceMove.issuerMatchesPayment,
      awaitingSecondApproval:
          waiting && !declared ||
          move == InvoiceMove.validatorsConfirmPayment ||
          move == InvoiceMove.validatorsDecideMatch ||
          move == InvoiceMove.validatorsDecideWriteoff ||
          move == InvoiceMove.issuerRefunds && (payBackWaits?.call(invoice.id) ?? false),
      onHold: held.contains(invoice.id),
      eInvoiceRejected:
          transmissions[invoice.id]?.status ==
          EInvoiceSubmissionStatus.rejected,
      remindersSent: journey.reminderCount,
      remindersExhausted: journey.reminderCount >= rules.levels,
      reminderDueLevel: journey.reminderDue,
      paidOn: stage == ReceivableStage.paid && match != null
          ? dayOf(match.matchedAt)
          : null,
      regroupedInto: folded ? numbers[invoice.settledByInvoiceId] ?? '' : '',
    );
  }
}

/// The stage of a document in [lifecycle]; a [credit] note that is not taken
/// off its invoice owes a refund until it is paid out.
ReceivableStage _stageOf(InvoiceLifecycle lifecycle, {required bool credit}) =>
    switch (lifecycle) {
      InvoiceLifecycle.erroneous ||
      InvoiceLifecycle.remainderCancelled => ReceivableStage.cancelled,
      InvoiceLifecycle.refunded => ReceivableStage.refunded,
      InvoiceLifecycle.takenOffInvoice => ReceivableStage.takenOff,
      _ when credit => ReceivableStage.refundOwed,
      InvoiceLifecycle.open ||
      InvoiceLifecycle.awaitingValidation ||
      InvoiceLifecycle.unverified => ReceivableStage.open, // #4959 never paid
      InvoiceLifecycle.partiallyPaid => ReceivableStage.partlyPaid,
      InvoiceLifecycle.paid || InvoiceLifecycle.settledWithCredit => ReceivableStage.paid,
      InvoiceLifecycle.credited => ReceivableStage.credited,
    };
