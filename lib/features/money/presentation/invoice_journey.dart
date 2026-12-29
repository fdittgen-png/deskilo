// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/time/calendar_days.dart';
import '../../events/domain/workspace_event.dart';
import '../domain/dunning.dart';
import '../domain/invoice_due.dart';
import 'invoice_status.dart';

/// #812 — the four steps every invoice walks through, in order. The same
/// four on every surface, so an issuer's hub and a member's face tell one
/// story: the document is ISSUED, the money is PAID, the payment is
/// CONFIRMED (declared → registered → matched → validated), the invoice
/// is CLOSED.
enum InvoiceStep { issued, payment, confirmation, closed }

/// Where one step stands on the journey bar.
enum InvoiceStepState {
  done,
  current,
  todo,

  /// The closed step of an ERRONEOUS invoice: it ended, but not by being
  /// paid.
  cancelled,
}

/// Whose move it is, and what the move is. ONE value per invoice, chosen
/// by priority: a pending decision beats a registered payment, which
/// beats a declared one, which beats waiting for the member to pay.
enum InvoiceMove {
  /// Open, nothing declared or registered: the member pays.
  memberPays,

  /// Partially paid, nothing new on the way: the member pays the rest.
  memberPaysRemainder,

  /// The member recorded "I paid" — another admin confirms it in Events
  /// (no self-approval, spec §9).
  adminConfirmsPayment,

  /// An admin recorded a payment FOR the member — the member confirms it
  /// in Events.
  memberConfirmsPayment,

  /// An admin recorded a payment for a customer without a login, who can
  /// confirm nothing: the validators decide alone.
  validatorsConfirmPayment,

  /// A confirmed payment sits on the member's ledger, not yet matched to
  /// this invoice: the issuer marks it paid.
  issuerMatchesPayment,

  /// The match is pending its validation quorum (0067).
  validatorsDecideMatch,

  /// The write-off of the remainder is pending its quorum (#504).
  validatorsDecideWriteoff,

  /// A credit note the workspace still has to pay out (#508).
  issuerRefunds,

  /// Tagged erroneous and not replaced yet: the issuer re-issues (0061).
  issuerReplaces,

  /// Closed — nothing is expected from anyone.
  none,
}

/// Who acts on an [InvoiceMove].
enum InvoiceMover { member, issuer, validators, nobody }

extension InvoiceMoveWho on InvoiceMove {
  InvoiceMover get who => switch (this) {
        InvoiceMove.memberPays ||
        InvoiceMove.memberPaysRemainder ||
        InvoiceMove.memberConfirmsPayment =>
          InvoiceMover.member,
        InvoiceMove.adminConfirmsPayment ||
        InvoiceMove.issuerMatchesPayment ||
        InvoiceMove.issuerRefunds ||
        InvoiceMove.issuerReplaces =>
          InvoiceMover.issuer,
        InvoiceMove.validatorsConfirmPayment ||
        InvoiceMove.validatorsDecideMatch ||
        InvoiceMove.validatorsDecideWriteoff =>
          InvoiceMover.validators,
        InvoiceMove.none => InvoiceMover.nobody,
      };
}

/// What the member's payment EVENTS say about an invoice — read once from
/// the feed, then handed to [InvoiceJourney.of] as plain facts so the
/// derivation stays pure and testable.
typedef InvoiceJourneyFacts = ({
  /// Sum of the member's PENDING payment events they recorded themselves
  /// ("I paid", awaiting another admin).
  int declaredCents,

  /// Sum of the member's PENDING payment events an admin recorded for
  /// them (awaiting the member, or the validators when the member has no
  /// login).
  int recordedForMemberCents,

  /// Whether the member has a login, without which they confirm nothing.
  bool memberHasLogin,

  /// Sum of the member's CONFIRMED payments booked since the invoice was
  /// issued (or since its standing partial match) — money on the ledger
  /// that no match has consumed yet, as far as the feed can tell.
  int registeredCents,

  /// Whether a write-off of the remainder is pending its quorum.
  bool writeoffPending,

  /// Whether a further payment of the invoice, beside its first one, waits for its approval: the reminder is held for it.
  bool partWaiting,

  /// #4892 — the documents the invoice's credit notes are read from (#4558):
  /// what they credited is no longer owed, nor reminded.
  Iterable<Invoice> credits,

  /// The matches by document: what was paid back on a credit note is owed again.
  Map<String, InvoiceMatch> matches,
});

/// Whether a further payment of invoice [invoiceId] waits for its approval among [events]. The first one waits as the
/// match of the invoice itself.
bool invoicePartWaits(String invoiceId, Iterable<WorkspaceEvent> events) => events.any(
  (e) =>
      e.type == EventType.invoicePayment &&
      e.isPending &&
      e.payload['invoice_id'] == invoiceId &&
      '${e.payload['additional']}' == 'true',
);

/// The facts of an invoice no payment event mentions.
const InvoiceJourneyFacts noJourneyFacts = (
  declaredCents: 0,
  recordedForMemberCents: 0,
  memberHasLogin: true,
  registeredCents: 0,
  writeoffPending: false,
  partWaiting: false,
  credits: <Invoice>[],
  matches: <String, InvoiceMatch>{},
);

/// [facts] with the documents [all] the invoice's credit notes are read from,
/// and the [matches] that say what was paid back on them.
InvoiceJourneyFacts withCredits(
  InvoiceJourneyFacts facts,
  Iterable<Invoice> all, [
  Map<String, InvoiceMatch> matches = const {},
]) => (
  declaredCents: facts.declaredCents,
  recordedForMemberCents: facts.recordedForMemberCents,
  memberHasLogin: facts.memberHasLogin,
  registeredCents: facts.registeredCents,
  writeoffPending: facts.writeoffPending,
  partWaiting: facts.partWaiting,
  credits: all,
  matches: matches,
);

/// Reads the [InvoiceJourneyFacts] of [invoice] out of the workspace's
/// event feed. A payment counts as registered when it was booked AFTER
/// the invoice (a payment recorded before issue was netted into the
/// document itself, 0063) — or after the standing partial match, which
/// consumed what came before it. [memberHasLogin] says whether the invoice's
/// member can confirm a payment recorded for them.
InvoiceJourneyFacts journeyFactsOf(
  Invoice invoice,
  InvoiceMatch? match,
  Iterable<WorkspaceEvent> events, {
  bool memberHasLogin = true,
}) {
  var declared = 0;
  var recordedForMember = 0;
  var registered = 0;
  var writeoffPending = false;
  final partialSince = match != null &&
          !match.pending &&
          match.settles == MatchResolution.underAccepted &&
          match.writeoffAt == null
      ? match.matchedAt
      : invoice.issuedAt;
  final partWaiting = invoicePartWaits(invoice.id, events);
  for (final event in events) {
    if (event.type == EventType.invoiceWriteoff) {
      if (event.isPending &&
          event.payload['invoice_id'] == invoice.id) {
        writeoffPending = true;
      }
      continue;
    }
    if (event.type != EventType.payment ||
        event.subjectMemberId != invoice.memberId) {
      continue;
    }
    final amount = (event.payload['amount_cents'] as num?)?.toInt() ?? 0;
    if (event.isPending) {
      if (event.actorIsSubject) {
        declared += amount;
      } else {
        recordedForMember += amount;
      }
      continue;
    }
    final confirmed = event.status == EventStatus.confirmed ||
        event.status == EventStatus.applied;
    if (confirmed && event.createdAt.isAfter(partialSince)) {
      registered += amount;
    }
  }
  return (
    declaredCents: declared,
    recordedForMemberCents: recordedForMember,
    memberHasLogin: memberHasLogin,
    registeredCents: registered,
    writeoffPending: writeoffPending,
    partWaiting: partWaiting,
    credits: const <Invoice>[],
    matches: const {},
  );
}

/// The customer's own pending payment declaration on [invoice]'s member
/// (the latest one): the event that Confirm and Not received decide, and the
/// day the customer says they paid (else the day they said so) and the
/// amount they say they paid. Payment
/// events are per member, not per invoice, as [journeyFactsOf] reads them.
({String eventId, DateTime paidOn, int amountCents})? declarationOf(
  Invoice invoice,
  Iterable<WorkspaceEvent> events,
) {
  WorkspaceEvent? latest;
  for (final e in events) {
    if (e.type == EventType.payment &&
        e.isPending &&
        e.actorIsSubject &&
        e.subjectMemberId == invoice.memberId &&
        (latest == null || e.createdAt.isAfter(latest.createdAt))) {
      latest = e;
    }
  }
  if (latest == null) return null;
  final paidOn = DateTime.tryParse(latest.payload['paid_on'] as String? ?? '');
  return (
    eventId: latest.id,
    paidOn: paidOn ?? latest.createdAt,
    amountCents: (latest.payload['amount_cents'] as num?)?.toInt() ?? 0,
  );
}

/// The journey of one invoice: its lifecycle, the state of each step, the
/// next move and the figures that move needs (what is still owed, the
/// due date, the reminder that is due). Derived, never stored.
class InvoiceJourney {
  const InvoiceJourney({
    required this.lifecycle,
    required this.move,
    required this.remainingCents,
    required this.dueOn,
    required this.daysToTerm,
    required this.reminderDue,
    required this.reminderCount,
    required this.facts,
    required this.replacedByNumber,
    this.settled = false,
  });

  final InvoiceLifecycle lifecycle;
  final InvoiceMove move;

  /// Positive: the member still owes it. Negative: the workspace owes it
  /// back (an open credit note). Zero: settled.
  final int remainingCents;

  /// The payment term: issue date plus the dunning rules' first delay —
  /// the same clock #726 reads.
  final DateTime dueOn;

  /// Days until the term (positive), 0 on the due day, past it (negative).
  final int daysToTerm;

  /// The reminder level the rules say is due now, or null.
  final int? reminderDue;
  final int reminderCount;
  final InvoiceJourneyFacts facts;
  final String replacedByNumber;

  /// #804 — regrouped into a settlement: THAT document is owed and
  /// chased; this one is closed here.
  final bool settled;

  bool get closed => move == InvoiceMove.none;

  /// Past the term while the member still has to pay.
  bool get overdue => _memberOwes && dueStateOf(daysToTerm) == DueState.late;

  /// On the due day while the member still has to pay: not late.
  bool get dueToday => _memberOwes && dueStateOf(daysToTerm) == DueState.dueToday;

  bool get _memberOwes =>
      move == InvoiceMove.memberPays || move == InvoiceMove.memberPaysRemainder;

  /// The state of every step, in journey order.
  Map<InvoiceStep, InvoiceStepState> get steps {
    if (lifecycle == InvoiceLifecycle.erroneous) {
      return const {
        InvoiceStep.issued: InvoiceStepState.done,
        InvoiceStep.payment: InvoiceStepState.todo,
        InvoiceStep.confirmation: InvoiceStepState.todo,
        InvoiceStep.closed: InvoiceStepState.cancelled,
      };
    }
    if (closed) {
      return const {
        InvoiceStep.issued: InvoiceStepState.done,
        InvoiceStep.payment: InvoiceStepState.done,
        InvoiceStep.confirmation: InvoiceStepState.done,
        InvoiceStep.closed: InvoiceStepState.done,
      };
    }
    final paying = switch (move) {
      InvoiceMove.memberPays ||
      InvoiceMove.memberPaysRemainder ||
      InvoiceMove.issuerRefunds =>
        true,
      _ => false,
    };
    return {
      InvoiceStep.issued: InvoiceStepState.done,
      InvoiceStep.payment:
          paying ? InvoiceStepState.current : InvoiceStepState.done,
      InvoiceStep.confirmation:
          paying ? InvoiceStepState.todo : InvoiceStepState.current,
      InvoiceStep.closed: InvoiceStepState.todo,
    };
  }

  /// Reads where [invoice] stands. The `last` of [reminder] is the business's
  /// calendar day of the last reminder ([reminderOnDay]), not its instant.
  static InvoiceJourney of({
    required Invoice invoice,
    required InvoiceMatch? match,
    required ({int count, DateTime last})? reminder,
    required DunningRules rules,
    required BusinessMoment at,
    InvoiceJourneyFacts facts = noJourneyFacts,
    String replacedByNumber = '',
  }) {
    final lifecycle = invoiceLifecycleOf(invoice, match, all: facts.credits, matches: facts.matches);
    final remaining = invoiceRemainingCents(invoice, match, all: facts.credits, matches: facts.matches);
    final settled = invoice.settledByInvoiceId != null &&
        (lifecycle == InvoiceLifecycle.open ||
            lifecycle == InvoiceLifecycle.partiallyPaid);
    final move = switch (lifecycle) {
      _ when settled => InvoiceMove.none,
      InvoiceLifecycle.paid || InvoiceLifecycle.settledWithCredit ||
      InvoiceLifecycle.credited || InvoiceLifecycle.takenOffInvoice ||
      InvoiceLifecycle.remainderCancelled || InvoiceLifecycle.refunded =>
        InvoiceMove.none,
      InvoiceLifecycle.erroneous => replacedByNumber.isEmpty
          ? InvoiceMove.issuerReplaces
          : InvoiceMove.none,
      InvoiceLifecycle.awaitingValidation || InvoiceLifecycle.unverified => InvoiceMove.validatorsDecideMatch, // #4959
      // #508 — a credit note is the WORKSPACE's debt: no member payment
      // is ever expected on it.
      InvoiceLifecycle.open when invoice.isCreditNote =>
        InvoiceMove.issuerRefunds,
      InvoiceLifecycle.open || InvoiceLifecycle.partiallyPaid =>
        _openMove(lifecycle, facts),
    };
    final count = reminder?.count ?? 0;
    final due = invoiceDue(dueOn: invoice.dueOn, issuedAt: invoice.issuedAt,
        termDays: rules.firstAfterDays, now: at.today);
    return InvoiceJourney(
      lifecycle: lifecycle,
      move: move,
      settled: settled,
      remainingCents: settled ? 0 : remaining,
      // #1231 — the payment term is a CALENDAR promise: a Duration loses or gains an hour across a
      // clock change, and this date is printed on the document and starts the dunning clock.
      dueOn: due.dueOn,
      daysToTerm: due.daysToTerm,
      reminderDue: remaining > 0 &&
              !settled &&
              (lifecycle == InvoiceLifecycle.open ||
                  lifecycle == InvoiceLifecycle.partiallyPaid)
          ? dueReminderLevel(
              dueOn: invoice.dueOn,
              issuedAt: invoice.issuedAt,
              reminderCount: count,
              lastReminderOn: reminder?.last,
              rules: rules,
              at: at,
            )
          : null,
      reminderCount: count,
      facts: facts,
      replacedByNumber: replacedByNumber,
    );
  }

  static InvoiceMove _openMove(
    InvoiceLifecycle lifecycle,
    InvoiceJourneyFacts facts,
  ) {
    // it is decided before anything else is asked for: the server holds the reminder and refuses to give up the rest
    if (facts.partWaiting) return InvoiceMove.validatorsDecideMatch;
    if (lifecycle == InvoiceLifecycle.partiallyPaid && facts.writeoffPending) {
      return InvoiceMove.validatorsDecideWriteoff;
    }
    if (facts.registeredCents > 0) return InvoiceMove.issuerMatchesPayment;
    if (facts.declaredCents > 0) return InvoiceMove.adminConfirmsPayment;
    if (facts.recordedForMemberCents > 0) {
      return facts.memberHasLogin
          ? InvoiceMove.memberConfirmsPayment
          : InvoiceMove.validatorsConfirmPayment;
    }
    return lifecycle == InvoiceLifecycle.partiallyPaid
        ? InvoiceMove.memberPaysRemainder
        : InvoiceMove.memberPays;
  }
}

/// #1913 — what is still owed on [invoice], as [invoiceBalanceOf] says it
/// (#4854): the journey, the reminder message and the server's
/// `invoice_dunning_state` agree. #4892 — [all] holds its credit notes: a
/// credited part is not owed, and a fully credited invoice is not reminded;
/// [matches] says what was paid back on them.
int invoiceRemainingCents(
  Invoice invoice,
  InvoiceMatch? match, {
  Iterable<Invoice> all = const [],
  Map<String, InvoiceMatch> matches = const {},
}) => invoiceBalanceOf(invoice, match, all: all, matches: matches).remainingCents;

/// [reminder] with the instant its last one was sent at as the business's
/// calendar day, by [dayOf]: the next level counts from that day.
({int count, DateTime last})? reminderOnDay(
  ({int count, DateTime last})? reminder,
  DateTime Function(DateTime instant) dayOf,
) => reminder == null
    ? null
    : (count: reminder.count, last: dayOf(reminder.last));
