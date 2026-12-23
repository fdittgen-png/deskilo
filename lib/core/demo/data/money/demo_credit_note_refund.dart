// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Paying a credit note back in the demo, whole or in parts, as credit_note_refund_check and credit_note_refund_pay do:
// the same refusals in the same order, and one part per payout with its day and its way.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import 'demo_issuing.dart';
import 'demo_payment_apply.dart';

Never _refuse(String message, String code, [String? details]) =>
    throw PostgrestException(message: message, code: code, details: details);

/// The calendar day of [at].
DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

/// What a payout of credit note [note] is refused for, and the amount it pays: [amountCents], or all that is due.
int demoRefundCheck(DemoMoney m, Invoice note, {int? amountCents, DateTime? day}) {
  if (note.isVoided) _refuse('invoice is voided', DkCode.dki03);
  if (note.totalCents >= 0) _refuse('not a credit note', DkCode.dkb02);
  final due = demoRefundDue(m, note);
  final match = m.invoiceMatchesStore[note.id];
  final waits =
      (m.creditNoteRefundsStore[note.id] ?? const []).any((r) => r.pending) ||
      (m.eventRepository?.events ?? const []).any(
        (e) =>
            e.type == EventType.refund &&
            e.status == EventStatus.pending &&
            e.payload['invoice_id'] == note.id,
      );
  if (waits ||
      match != null && (due <= 0 || match.pending || match.settles != MatchResolution.refunded)) {
    _refuse('invoice already matched', DkCode.dki06);
  }
  if (due <= 0) _refuse('nothing is to be paid back on this credit note', DkCode.dki11);
  if (amountCents != null && amountCents <= 0) {
    _refuse('the amount to pay back is more than zero', DkCode.dkb02, 'refund_amount');
  }
  if (amountCents != null && amountCents > due) {
    _refuse('more is to be paid back than is still due on this credit note', DkCode.dk409);
  }
  if (day != null) {
    if (_dayOf(day).isAfter(_dayOf(m.clock()))) {
      _refuse('the day of a payment is not after today', DkCode.dkb02, 'refund_day_future');
    }
    if (_dayOf(day).isBefore(_dayOf(note.issuedAt))) {
      _refuse('the day of a payment is not before the credit note', DkCode.dkb02, 'refund_day_before');
    }
  }
  return amountCents ?? due;
}

/// Asks for the approval a payout of [note] needs, where the business wants one: the event that decides, else null.
String? demoRefundRequest(DemoMoney m, Invoice note, {String text = '', int? amountCents, DateTime? day, RefundWay? way}) {
  final amount = demoRefundCheck(m, note, amountCents: amountCents, day: day);
  final events = m.eventRepository;
  if (!m.refundPolicyConfigured || events == null) return null;
  final id = 'refund-${events.events.length + 1}';
  events.events.add(
    WorkspaceEvent(
      id: id,
      workspaceId: note.workspaceId,
      type: EventType.refund,
      action: EventAction.created,
      actorMemberId: events.respondingMemberId,
      subjectMemberId: note.memberId,
      payload: {
        'invoice_id': note.id,
        'number': note.number,
        'amount_cents': amount,
        'note': text.trim(),
        'part_cents': ?amountCents,
        if (day != null) 'day': isoDay(day),
        'way': ?way?.wire,
      },
      status: EventStatus.pending,
      createdAt: m.clock(),
    ),
  );
  return id;
}

/// Pays [note] back, whole or the part [amountCents], on [day] (today when null), the way [way]. The way credit pays
/// nothing out: the part becomes credit for the customer's next invoice.
void demoRefundPay(DemoMoney m, Invoice note, {String text = '', int? amountCents, DateTime? day, RefundWay? way}) {
  final amount = demoRefundCheck(m, note, amountCents: amountCents, day: day);
  final now = m.clock();
  final kept = way == RefundWay.credit;
  final trimmed = text.trim();
  final paidAt = day == null ? now : DateTime(day.year, day.month, day.day, 12);
  final waits = m.matchPolicyConfigured;
  final before = m.invoiceMatchesStore[note.id];
  if (!waits) {
    final id = 'ledger-refund-${m.ledger.length + 1}';
    if (kept) m.keptRefundCredits.add(id);
    m.ledger.add(
      LedgerEntry(
        id: id,
        memberId: note.memberId,
        kind: kept ? LedgerKind.credit : LedgerKind.charge,
        category: kept ? LedgerCategory.adjustment : LedgerCategory.refund,
        amountCents: amount,
        description:
            '${kept ? 'Credit note' : 'Refund'} ${note.number}'
            '${trimmed.isEmpty ? '' : ' — $trimmed'}',
        period: yearMonth(paidAt.year, paidAt.month),
        createdAt: now,
      ),
    );
  }
  m.creditNoteRefundsStore.putIfAbsent(note.id, () => []).add(
    CreditNoteRefund(
      invoiceId: note.id,
      amountCents: amount,
      paidAt: paidAt,
      way: way,
      note: trimmed,
      pending: waits,
      byName: demoActorOf(m),
    ),
  );
  // A further part that waits, or one kept as credit, waits as its part alone; what stands is one sum per credit note.
  if (waits && (kept || before != null)) return;
  m.invoiceMatchesStore[note.id] = InvoiceMatch(
    invoiceId: note.id,
    paidCents: (before?.paidCents.abs() ?? 0) + amount,
    resolution: MatchResolution.refunded.wire,
    note: trimmed.isEmpty ? before?.note ?? '' : trimmed,
    status: (waits ? MatchStatus.pending : MatchStatus.confirmed).wire,
    matchedAt: now,
    byName: demoActorOf(m),
  );
}
