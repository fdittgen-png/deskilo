// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3671 -- one payment over several invoices, in the demo: the rules and the
// words of `apply_payment_to_invoices` (0718). Every part is checked against
// its invoice and against what is left of the payment; each part is one
// match (exact when it equals what is due, else under_accepted); all of it or
// none of it is kept.
import 'dart:math';

import 'package:deskilo/features/money/domain/invoice_commands.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../bank_unmatch_in.dart' show demoRecordMatchPayment;
import '../demo_money.dart';
import 'demo_waiting_match.dart';

/// What [DemoInvoiceCommands.matchInvoice] takes.
typedef DemoMatch = Future<void> Function({
  required String invoiceId,
  required String paymentLedgerId,
  required MatchResolution resolution,
  String note,
  int? amountCents,
});

/// Applies [paymentLedgerId] to [allocations] on the money store [m], one
/// [match] per part; a refused part undoes the parts before it.
Future<PaymentApplied> applyPaymentInDemo(
  DemoMoney m,
  DemoMatch match, {
  required String paymentLedgerId,
  required List<PaymentAllocation> allocations,
  String note = '',
}) async {
  if (allocations.isEmpty) throw StateError('no invoice to pay');
  final payment = m.ledger
      .where(
        (e) =>
            e.id == paymentLedgerId &&
            e.kind == LedgerKind.credit &&
            (e.category == LedgerCategory.payment ||
                e.category == LedgerCategory.adjustment),
      )
      .firstOrNull;
  if (payment == null) throw StateError('unknown payment');
  demoRefuseWaitingCredit(m, payment.id);
  final left = m.remainingOf(payment);
  if ({for (final a in allocations) a.invoiceId}.length != allocations.length) {
    throw StateError('an invoice appears twice');
  }
  final currency = m.invoiceCommands.currency;
  var total = 0;
  final parts = <(String invoiceId, int amount, bool exact)>[];
  for (final a in allocations) {
    if (a.amountCents <= 0) throw StateError('each part is a positive amount');
    final invoice = m.invoices.where((i) => i.id == a.invoiceId).firstOrNull;
    if (invoice == null || invoice.memberId != payment.memberId) {
      throw StateError('an invoice is not of this payer');
    }
    if (invoice.currency != currency) {
      throw StateError("an invoice is not in the business's currency");
    }
    final due = demoStillDue(m, invoice);
    if (a.amountCents > due) {
      throw StateError('a part is more than what is due on its invoice');
    }
    total += a.amountCents;
    if (total > left) {
      throw StateError('the parts are more than what is left of the payment');
    }
    parts.add((invoice.id, a.amountCents, a.amountCents == due));
  }
  await demoAllOrNone(m, () async {
    for (final (invoiceId, amount, exact) in parts) {
      final before = m.invoiceMatchesStore[invoiceId];
      await match(
        invoiceId: invoiceId,
        paymentLedgerId: paymentLedgerId,
        resolution: exact ? MatchResolution.exact : MatchResolution.underAccepted,
        note: note,
        amountCents: amount,
      );
      // The junction keeps one row per part, as the server does (#2380).
      demoRecordMatchPayment(m, invoiceId, before);
    }
  });
  return PaymentApplied(invoices: parts.length, leftCents: left - total);
}

/// Runs [write] on the money store [m]; when it is refused, everything it
/// changed there is put back, as the server's transaction does.
Future<void> demoAllOrNone(DemoMoney m, Future<void> Function() write) async {
  final matches = Map.of(m.invoiceMatchesStore);
  final used = Map.of(m.usedPaymentCents);
  final rows = {
    for (final e in m.invoiceMatchPaymentsStore.entries)
      e.key: List.of(e.value),
  };
  final ledgerLength = m.ledger.length;
  final events = m.eventRepository?.events;
  final eventLength = events?.length;
  try {
    await write();
  } on Object {
    m.invoiceMatchesStore
      ..clear()
      ..addAll(matches);
    m.usedPaymentCents
      ..clear()
      ..addAll(used);
    m.invoiceMatchPaymentsStore
      ..clear()
      ..addAll(rows);
    m.ledger.removeRange(ledgerLength, m.ledger.length);
    if (events != null && eventLength != null) {
      events.removeRange(eventLength, events.length);
    }
    rethrow;
  }
}

/// The live credit notes of [invoice]: not cancelled, in its currency, and not carried by a settlement.
Iterable<Invoice> _creditNotesOf(DemoMoney m, Invoice invoice) => m.invoices.where(
  (c) =>
      c.creditOfInvoiceId == invoice.id &&
      c.totalCents < 0 &&
      c.currency == invoice.currency &&
      !c.isVoided &&
      c.settledByInvoiceId == null,
);

/// What of credit note [note] is not paid back yet; a payout that awaits its approval counts as paid back.
int _notPaidBack(DemoMoney m, Invoice note) {
  final match = m.invoiceMatchesStore[note.id];
  final paidBack = match?.settles == MatchResolution.refunded ? match!.paidCents.abs() : 0;
  return -note.totalCents - paidBack;
}

/// What is settled of [invoice] in the demo, as `invoice_settled_cents`: its live credit notes less what was paid back
/// on them, and what its match paid less what of it was kept as a credit on the account.
int demoSettledCents(DemoMoney m, Invoice invoice) {
  final match = m.invoiceMatchesStore[invoice.id];
  final credited = _creditNotesOf(m, invoice).fold(0, (sum, c) => sum + _notPaidBack(m, c));
  final paid = match == null || match.pending ? 0 : match.paidCents;
  return credited + paid - demoKeptCredit(m, invoice.id);
}

/// Whether a confirmed payment and the credit notes of [invoice] settle it together, as `invoice_settled_by_payment`: one
/// its credit notes cover alone was taken back, and a part paid on it buys nothing.
bool demoSettledByPayment(DemoMoney m, Invoice invoice) {
  final match = m.invoiceMatchesStore[invoice.id];
  if (match == null || match.pending || match.paidCents <= 0) return false;
  final credited = _creditNotesOf(m, invoice).fold(0, (sum, c) => sum - c.totalCents);
  return demoSettledCents(m, invoice) >= invoice.totalCents && credited < invoice.totalCents;
}

/// What the payments of invoice [invoiceId] left as a credit on the account, of the credits made [before] an instant.
int demoKeptCredit(DemoMoney m, String invoiceId, {bool Function(DateTime at)? before}) => m.ledger
    .where((e) => m.creditsMade[e.id]?.invoiceId == invoiceId && (before == null || before(e.createdAt)))
    .fold(0, (sum, e) => sum + e.amountCents);

/// What of credit note [note] its invoice used up before the rest of that invoice was written off under [match], as
/// `credit_note_used_up_cents`: the invoice takes its credit notes among [documents] first, the oldest first, each with
/// what [openOf] says was not paid back on it. Only what is beyond the invoice is still a credit.
int demoCreditUsedUp(
  Invoice note, {
  required Iterable<Invoice> documents,
  required InvoiceMatch? match,
  required int Function(Invoice note) openOf,
}) {
  if (match == null || match.pending || match.writeoffAt == null) return 0;
  final credited = documents.where((i) => i.id == note.creditOfInvoiceId).firstOrNull;
  if (credited == null || note.totalCents >= 0) return 0;
  bool isOlder(Invoice c) => switch (c.issuedAt.compareTo(note.issuedAt)) {
    0 => c.id.compareTo(note.id) < 0,
    final order => order < 0,
  };
  final older = documents
      .where((c) => c.creditOfInvoiceId == credited.id && c.currency == note.currency && c.totalCents < 0 && isOlder(c))
      .fold(0, (sum, c) => sum + openOf(c));
  return min(openOf(note), max(0, credited.totalCents - match.paidCents - older));
}

/// What the customer's statement and account keep of [document] under [match], as `customer_statement_items` and
/// `member_account` do: an invoice what its payments did not cover, also once it is settled (its credit note, below
/// zero, covers that), with [kept] of them a credit on the account; a credit note what was not paid back, below zero;
/// nothing once the remainder is written off.
int demoAccountLeft(Invoice document, InvoiceMatch? match, {required int kept}) {
  if (match == null || match.pending) return document.totalCents;
  if (match.writeoffAt != null) return 0;
  if (document.totalCents >= 0) return max(0, document.totalCents - match.paidCents + kept);
  return match.settles == MatchResolution.refunded ? min(0, document.totalCents + match.paidCents.abs()) : 0;
}

/// What is still due on [invoice] in the demo, as `invoice_still_due_cents`: the total less what is settled, less the
/// payments that await approval, never below zero.
int demoStillDue(DemoMoney m, Invoice invoice) {
  final match = m.invoiceMatchesStore[invoice.id];
  final waiting = match != null && match.pending
      ? match.paidCents
      : (m.invoiceMatchPaymentsStore[invoice.id] ?? const <InvoiceMatch>[])
            .where((p) => p.pending)
            .fold(0, (sum, p) => sum + p.paidCents);
  return max(0, invoice.totalCents - demoSettledCents(m, invoice) - waiting);
}

/// What is to be paid back on credit note [note] in the demo, as `credit_note_refund_due_cents`: what its invoice has
/// beyond its total, the newest credit note first, at most its own amount. One that names no invoice, or whose invoice a
/// settlement carries, is to be paid back whole.
int demoRefundDue(DemoMoney m, Invoice note) {
  if (note.totalCents >= 0 || note.isVoided || note.settledByInvoiceId != null) return 0;
  final own = _notPaidBack(m, note);
  final credited = m.invoices.where((i) => i.id == note.creditOfInvoiceId).firstOrNull;
  if (credited == null || credited.settledByInvoiceId != null) return max(0, own);
  final newer = _creditNotesOf(m, credited)
      .where((c) => switch (c.issuedAt.compareTo(note.issuedAt)) {
        0 => c.id.compareTo(note.id) > 0,
        final later => later > 0,
      })
      .fold(0, (sum, c) => sum + _notPaidBack(m, c));
  return max(0, min(own, demoSettledCents(m, credited) - credited.totalCents - newer));
}

/// The open invoices of [paymentLedgerId]'s payer and what each can take of
/// it now, as `payment_invoice_capacity_v1` (0718), oldest issued first.
List<InvoiceCapacity> paymentCapacityInDemo(
  DemoMoney m,
  String paymentLedgerId,
) {
  final payment = m.ledger.where((e) => e.id == paymentLedgerId).firstOrNull;
  if (payment == null) throw StateError('unknown payment');
  final currency = m.invoiceCommands.currency;
  final out = <(DateTime, InvoiceCapacity)>[];
  for (final i in m.invoices) {
    if (i.memberId != payment.memberId ||
        i.currency != currency ||
        i.isVoided ||
        i.settledByInvoiceId != null) {
      continue;
    }
    final match = m.invoiceMatchesStore[i.id];
    final held = match?.pending ?? false;
    if (match != null &&
        !held &&
        (match.settles != MatchResolution.underAccepted || match.writeoffAt != null)) {
      continue;
    }
    final waiting =
        held ||
        (m.invoiceMatchPaymentsStore[i.id] ?? const <InvoiceMatch>[]).any(
          (p) => p.pending,
        );
    final due = demoStillDue(m, i);
    if (due <= 0 && !waiting) continue;
    out.add((
      i.issuedAt,
      InvoiceCapacity(invoiceId: i.id, stillDueCents: due, canTake: due > 0 && !held),
    ));
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, c) in out) c];
}
