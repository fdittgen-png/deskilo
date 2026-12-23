// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Paying a credit note back in the demo, whole or in parts, as credit_note_refund_check and credit_note_refund_pay do:
// the same refusals in the same order, one part per payout with its day and its way, and what a second person decides.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import 'demo_issuing.dart';
import 'demo_payment_apply.dart';

/// Refuses as the server does, with its [code] and [details].
Never _refuse(String message, String code, [String? details]) =>
    throw PostgrestException(message: message, code: code, details: details);

/// The calendar day of [at].
DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

/// What a payout of credit note [note] is refused for, and the amount it pays: [amountCents], or all that is due.
int _refundCheck(DemoMoney m, Invoice note, {int? amountCents, DateTime? day}) {
  if (note.isVoided) _refuse('invoice is voided', DkCode.dki03);
  if (note.totalCents >= 0) _refuse('not a credit note', DkCode.dkb02);
  final due = demoRefundDue(m, note);
  final match = m.invoiceMatchesStore[note.id];
  final waits =
      (m.creditNoteRefundsStore[note.id] ?? const []).any((r) => r.pending) ||
      (m.eventRepository?.refundWaits(note.id) ?? false);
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
String? demoRefundRequest(
  DemoMoney m,
  Invoice note, {
  String text = '',
  int? amountCents,
  DateTime? day,
  RefundWay? way,
}) {
  final amount = _refundCheck(m, note, amountCents: amountCents, day: day);
  final events = m.eventRepository;
  // The limit is on the credit note, not on one payout: else many small ones would never need a second person.
  final together = amount + (m.invoiceMatchesStore[note.id]?.paidCents.abs() ?? 0);
  if (!m.refundPolicyConfigured || together < m.refundPolicyMinCents || events == null) return null;
  return events.requestRefund(
    workspaceId: note.workspaceId,
    subjectMemberId: note.memberId,
    at: m.clock(),
    payload: {
      'invoice_id': note.id,
      'number': note.number,
      'amount_cents': amount,
      'note': text.trim(),
      'part_cents': ?amountCents,
      if (day != null) 'day': isoDay(day),
      'way': ?way?.wire,
    },
  );
}

/// Pays [note] back, whole or the part [amountCents], on [day] (today when null), the way [way]. The way credit pays
/// nothing out: the part becomes credit for the customer's next invoice. Where a payment needs a second person, the
/// part waits with its request until [demoRefundPartDecided] is told the answer.
void demoRefundPay(DemoMoney m, Invoice note, {String text = '', int? amountCents, DateTime? day, RefundWay? way}) {
  final amount = _refundCheck(m, note, amountCents: amountCents, day: day);
  final now = m.clock();
  final trimmed = text.trim();
  final waits = m.matchPolicyConfigured;
  final before = m.creditNoteRefundsStore[note.id]?.length ?? 0;
  final part = CreditNoteRefund(
    // counted per credit note, so that parts recorded at one moment keep their order
    id: '${note.id}-refund-${'${before + 1}'.padLeft(4, '0')}',
    invoiceId: note.id,
    amountCents: amount,
    paidAt: day == null ? now : DateTime(day.year, day.month, day.day, 12),
    recordedAt: now,
    way: way,
    note: trimmed,
    pending: waits,
    byName: demoActorOf(m),
  );
  m.creditNoteRefundsStore.putIfAbsent(note.id, () => []).add(part);
  if (!waits) return _stands(m, note, part);
  final eventId = _askForPart(m, note, part);
  // A further part that waits, or one kept as credit, waits as its part alone; what stands is one sum per credit note.
  if (part.keptAsCredit || m.invoiceMatchesStore[note.id] != null) return;
  m.invoiceMatchesStore[note.id] = InvoiceMatch(
    invoiceId: note.id,
    paidCents: amount,
    resolution: MatchResolution.refunded.wire,
    note: trimmed,
    status: MatchStatus.pending.wire,
    matchedAt: now,
    byName: part.byName,
    eventId: eventId,
  );
}

/// Files the request that decides [part] of [note]; answers its id, null in a space without requests.
String? _askForPart(DemoMoney m, Invoice note, CreditNoteRefund part) => m.eventRepository?.requestRefundPart(
  workspaceId: note.workspaceId,
  subjectMemberId: note.memberId,
  at: m.clock(),
  payload: {
    'invoice_id': note.id,
    'number': note.number,
    'due_cents': note.totalCents,
    'paid_cents': part.amountCents,
    'amount_cents': part.amountCents,
    'resolution': MatchResolution.refunded.wire,
    'note': part.note,
    'day': isoDay(part.paidAt),
    'way': ?part.way?.wire,
  },
);

/// Counts [part] of [note]: its entry on the customer's account, and the one sum of all parts that stand.
void _stands(DemoMoney m, Invoice note, CreditNoteRefund part) {
  final now = m.clock();
  final kept = part.keptAsCredit;
  final id = 'ledger-refund-${m.ledger.length + 1}';
  if (kept) m.keptRefundCredits.add(id);
  m.ledger.add(
    LedgerEntry(
      id: id,
      memberId: note.memberId,
      kind: kept ? LedgerKind.credit : LedgerKind.charge,
      category: kept ? LedgerCategory.adjustment : LedgerCategory.refund,
      amountCents: part.amountCents,
      description:
          '${kept ? 'Credit note' : 'Refund'} ${note.number}'
          '${part.note.isEmpty ? '' : ' — ${part.note}'}',
      period: yearMonth(part.paidAt.year, part.paidAt.month),
      createdAt: now,
    ),
  );
  final before = m.invoiceMatchesStore[note.id];
  m.invoiceMatchesStore[note.id] = InvoiceMatch(
    invoiceId: note.id,
    paidCents: (before == null || before.pending ? 0 : before.paidCents.abs()) + part.amountCents,
    resolution: MatchResolution.refunded.wire,
    note: part.note.isEmpty ? before?.note ?? '' : part.note,
    matchedAt: now,
    byName: part.byName,
    eventId: before?.eventId,
  );
}

/// Pays the credit note of an approved request back, as its [payload] asked for it.
void demoRefundApproved(DemoMoney m, Map<String, Object?> payload) {
  final note = m.invoices.where((i) => i.id == payload['invoice_id']).firstOrNull;
  if (note == null) return;
  demoRefundPay(
    m,
    note,
    text: payload['note'] as String? ?? '',
    amountCents: (payload['part_cents'] as num?)?.toInt(),
    day: DateTime.tryParse(payload['day'] as String? ?? ''),
    way: RefundWay.fromWire(payload['way'] as String?),
  );
}

/// What a decision does to the part of the credit note [noteId] that waits, as credit_note_refund_decided does:
/// [accepted], it counts; refused or taken back, it goes, and its amount can be paid back again.
void demoRefundPartDecided(DemoMoney m, Object? noteId, {required bool accepted}) {
  final note = m.invoices.where((i) => i.id == noteId).firstOrNull;
  final parts = m.creditNoteRefundsStore[noteId] ?? const [];
  final part = parts.where((r) => r.pending).firstOrNull;
  if (note == null || part == null) return;
  parts.remove(part);
  if (m.invoiceMatchesStore[note.id]?.pending ?? false) m.invoiceMatchesStore.remove(note.id);
  if (!accepted) return;
  final stands = part.confirmed();
  parts.add(stands);
  _stands(m, note, stands);
}
