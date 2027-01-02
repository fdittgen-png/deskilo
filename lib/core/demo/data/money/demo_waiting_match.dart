// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment matched to an invoice in a business that approves its matches, in the Demo: the match waits with its
// request, a credit it kept of the payment is on the account and pays nothing, and the decision makes it count or undoes
// it, by the server's rules (match_invoice_part, refuse_waiting_match_credit and release_invoice_payment).
import 'dart:convert';

import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/ledger_entry_text.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import 'demo_payment_apply.dart' show demoStillDue;
import 'demo_payment_day.dart';

/// The payments matched to invoice [invoiceId]: its one match, and a row for each payment where rows are kept.
Iterable<InvoiceMatch> _matchesOf(DemoMoney m, String invoiceId) => [
  ?m.invoiceMatchesStore[invoiceId],
  ...?m.invoiceMatchPaymentsStore[invoiceId],
];

/// Whether credit [creditId] was kept by a match that still waits for its approval, as `match_credit_waits`.
bool demoCreditWaits(DemoMoney m, String creditId) {
  final made = m.creditsMade[creditId];
  if (made == null) return false;
  // An invoice takes a payment once, so the two together name the match that made the credit.
  return _matchesOf(m, made.invoiceId).any((p) => p.pending && p.paymentLedgerId == made.paymentId);
}

/// Refuses (DKI12) the use of credit [creditId] while its match waits; any other credit or payment passes.
void demoRefuseWaitingCredit(DemoMoney m, String creditId) {
  if (!demoCreditWaits(m, creditId)) return;
  throw const PostgrestException(
    message: 'this credit waits for the approval of its payment: approve or reject that payment first',
    code: DkCode.dki12,
  );
}

/// Keeps the [cents] that [payment] paid above what [invoice] owed as a credit on the account; it remembers both, as the
/// server's match row does.
void demoCreditTheRest(DemoMoney m, Invoice invoice, LedgerEntry payment, int cents, String note) {
  final now = m.clock();
  // The id holds the payment too: a rejected match takes its credit away, and the count alone would come again.
  final id = 'ledger-credit-${m.ledger.length + 1}-${payment.id}';
  m.creditsMade[id] = (paymentId: payment.id, invoiceId: invoice.id);
  m.ledger.add(
    LedgerEntry(
      id: id,
      memberId: invoice.memberId,
      kind: LedgerKind.credit,
      category: LedgerCategory.adjustment,
      amountCents: cents,
      description: 'Credit note ${invoice.number}${note.isEmpty ? '' : ' — $note'}',
      textFacts: {
        'kind': LedgerWords.creditKeptKind,
        'version': 1,
        'values': {'number': invoice.number, if (note.isNotEmpty) 'note': note},
      },
      period: yearMonth(now.year, now.month),
      createdAt: now,
      // A credit that waits is assigned by a person, also once it is approved: no month deducts it by itself.
      allocationMode: m.matchPolicyConfigured ? 'explicit' : payment.allocationMode,
    ),
  );
}

/// Files the request that decides a match of [paidCents] on [invoice]; answers its id, as the match keeps it, or null
/// when no rule asks for an approval or the space has no requests.
String? demoAskForMatch(DemoMoney m, Invoice invoice, int paidCents, MatchResolution resolution) {
  final requests = m.eventRepository;
  if (!m.matchPolicyConfigured || requests == null) return null;
  final id = 'invpay-${requests.events.length + 1}';
  requests.events.add(
    WorkspaceEvent(
      id: id,
      workspaceId: invoice.workspaceId,
      type: EventType.invoicePayment,
      action: EventAction.created,
      // whoever recorded the match, not the first member
      actorMemberId: requests.respondingMemberId,
      subjectMemberId: invoice.memberId,
      payload: {
        'invoice_id': invoice.id,
        'number': invoice.number,
        'due_cents': demoStillDue(m, invoice),
        'paid_cents': paidCents,
        'amount_cents': paidCents,
        'resolution': resolution.wire,
        // beside a payment that stands already it is a further part, as the server says it
        'additional': m.invoiceMatchesStore.containsKey(invoice.id),
      },
      status: EventStatus.pending,
      createdAt: m.clock(),
    ),
  );
  return id;
}

/// Files the request that decides the collective invoice [settlement], where payments are approved, as `settle_invoices` does.
void demoAskForSettlement(DemoMoney m, Invoice settlement) {
  final requests = m.eventRepository;
  if (!m.matchPolicyConfigured || requests == null) return;
  requests.events.add(
    WorkspaceEvent(
      id: 'invsettle-${requests.events.length + 1}',
      workspaceId: settlement.workspaceId,
      type: EventType.invoicePayment,
      action: EventAction.created,
      actorMemberId: requests.respondingMemberId,
      subjectMemberId: settlement.memberId,
      payload: {
        'invoice_id': settlement.id,
        'number': settlement.number,
        'kind': 'settlement',
        'amount_cents': settlement.totalCents,
      },
      status: EventStatus.pending,
      createdAt: m.clock(),
    ),
  );
}

/// Whether the collective invoice [settlement] owes nothing and still waits for its yes, or got a no: what it collects is not
/// paid then. With something to pay the confirmed payment decides.
bool demoSettlementUnapproved(DemoMoney m, Invoice settlement) =>
    settlement.kind == InvoiceKind.settlement &&
    settlement.totalCents <= 0 &&
    (m.eventRepository?.events ?? const <WorkspaceEvent>[]).any(
      (e) =>
          e.type == EventType.invoicePayment &&
          e.payload['kind'] == 'settlement' &&
          e.payload['invoice_id'] == settlement.id &&
          (e.status == EventStatus.pending || e.status == EventStatus.rejected),
    );

/// A no to the collective invoice [payload] names lets its invoices go and voids it, as `release_invoice_payment` does.
void demoSettlementRefused(DemoMoney m, Map<String, Object?> payload) {
  final refused = payload['invoice_id'];
  for (final (at, invoice) in m.invoices.indexed.toList()) {
    if (invoice.settledByInvoiceId == refused) m.invoices[at] = invoice.copyWith(settledByInvoiceId: null);
    if (invoice.id == refused && !invoice.isVoided) {
      m.invoices[at] = invoice.copyWith(voidedAt: m.clock(), voidedByName: 'validation');
    }
  }
}

/// Keeps [part], a further payment of an invoice under its standing match, as a row that waits: the match grows only once
/// the payment is approved.
void demoAddWaitingPart(DemoMoney m, InvoiceMatch standing, InvoiceMatch part) {
  final rows = m.invoiceMatchPaymentsStore;
  rows[part.invoiceId] = [...(rows[part.invoiceId] ?? [standing]), part];
}

/// The match, or the further payment of one, that waits for request [eventId]; null when none does.
InvoiceMatch? _waitingPart(DemoMoney m, String eventId) => [
  ...m.invoiceMatchesStore.values,
  for (final rows in m.invoiceMatchPaymentsStore.values) ...rows,
].where((p) => p.pending && p.eventId == eventId).firstOrNull;

/// The credits [part] kept of its payment.
List<String> _creditsOf(DemoMoney m, InvoiceMatch part) => [
  for (final MapEntry(key: id, value: made) in m.creditsMade.entries)
    if (made == (paymentId: part.paymentLedgerId, invoiceId: part.invoiceId)) id,
];

/// Refuses (DKI13) the rejection of [request] when the credit its match kept already pays an invoice, and names that
/// invoice: taking the credit back would take its money without a word.
void demoRefuseTakenCredit(DemoMoney m, WorkspaceEvent request) {
  final part = _waitingPart(m, request.id);
  if (part == null) return;
  final credits = _creditsOf(m, part);
  for (final invoice in m.invoices) {
    if (!_matchesOf(m, invoice.id).any((p) => credits.contains(p.paymentLedgerId))) continue;
    throw PostgrestException(
      message: 'the credit of this payment already pays an invoice: undo that first',
      code: DkCode.dki13,
      details: jsonEncode({'number': invoice.number}),
    );
  }
}

/// Whether a payment on [day] is refused, as the server's book_period_dated_guard refuses it: the books of that day are
/// closed, and it is not today.
bool demoPaidInClosedBooks(DemoMoney m, DateTime day) {
  return isoDay(day) != isoDay(m.standaloneInvoiceCommands.today) && (m.booksClosedOn?.call(day) ?? false);
}

/// Refuses (DKB08) to confirm the payment [request] when the books of its day were closed while it waited: it goes on
/// waiting.
void demoRefuseClosedPayment(DemoMoney m, WorkspaceEvent request) {
  if (request.type != EventType.payment) return;
  final day = DateTime.tryParse(request.payload['paid_on'] as String? ?? '');
  if (day == null || !demoPaidInClosedBooks(m, day)) return;
  throw PostgrestException(
    message: 'this payment is dated inside a closed period of the books: it is booked in the open period',
    code: DkCode.dkb08,
    details: jsonEncode({'day': isoDay(day), 'what': 'payment'}),
  );
}

/// What the decision of [request] does to the match that waits for it. [accepted], it counts; else it goes: the credit it
/// kept, the invoice's payment and what it took of the payment.
void demoMatchDecided(DemoMoney m, WorkspaceEvent request, {required bool accepted}) {
  final part = _waitingPart(m, request.id);
  if (part == null) return;
  if (accepted) return _stands(m, part);
  _undo(m, part);
  if (part.paymentLedgerId case final payment?) m.onPartNotApproved?.call(payment, request.id);
}

/// Makes the [waiting] part count from the day the money came: as the invoice's match, or added to the one that stands.
void _stands(DemoMoney m, InvoiceMatch waiting) {
  final id = waiting.invoiceId;
  final invoice = m.invoices.where((i) => i.id == id).firstOrNull;
  final payment = m.ledger.where((e) => e.id == waiting.paymentLedgerId).firstOrNull;
  final part = invoice == null || payment == null
      ? waiting
      : waiting.copyWith(matchedAt: demoPaymentDay(m, invoice, payment));
  final standing = m.invoiceMatchesStore[id];
  final confirmed = MatchStatus.confirmed.wire;
  if (m.invoiceMatchPaymentsStore[id] case final rows?) {
    m.invoiceMatchPaymentsStore[id] = [
      for (final p in rows)
        if (p.eventId == part.eventId) p.copyWith(status: confirmed, matchedAt: part.matchedAt) else p,
    ];
  }
  m.invoiceMatchesStore[id] = standing == null || standing.eventId == part.eventId
      ? (standing ?? part).copyWith(status: confirmed, matchedAt: part.matchedAt)
      : standing.copyWith(
          paidCents: standing.paidCents + part.paidCents,
          resolution: part.resolution,
          note: part.note.isEmpty ? standing.note : part.note,
          paymentLedgerId: part.paymentLedgerId,
          matchedAt: demoLastPaymentDay(standing.matchedAt, part.matchedAt),
          byName: part.byName,
        );
}

/// Takes the waiting [part] back: the invoice is open for its amount again and the payment free again.
void _undo(DemoMoney m, InvoiceMatch part) {
  final id = part.invoiceId;
  final credits = _creditsOf(m, part);
  m.ledger.removeWhere((e) => credits.contains(e.id));
  credits.forEach(m.creditsMade.remove);
  if (m.invoiceMatchesStore[id]?.eventId == part.eventId) m.invoiceMatchesStore.remove(id);
  final rest = [
    for (final p in m.invoiceMatchPaymentsStore[id] ?? const <InvoiceMatch>[])
      if (p.eventId != part.eventId) p,
  ];
  rest.isEmpty ? m.invoiceMatchPaymentsStore.remove(id) : m.invoiceMatchPaymentsStore[id] = rest;
  final payment = part.paymentLedgerId;
  if (payment == null) return;
  final used = (m.usedPaymentCents[payment] ?? 0) - part.paidCents;
  used > 0 ? m.usedPaymentCents[payment] = used : m.usedPaymentCents.remove(payment);
}
