// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment recorded on an invoice in one step, in the Demo, by the rules of take_invoice_payment_v1: a part leaves the
// rest open, what is above the amount due stays the customer's credit, the same request books nothing twice, and where a
// second person decides the payment it waits.
import 'dart:math';

import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../codes/dk_code.dart';
import '../../../failure/app_failure.dart';
import '../demo_money.dart';
import 'demo_payment_apply.dart' show demoStillDue;

/// The payments recorded on the invoices of one space.
class DemoInvoicePayments {
  DemoInvoicePayments(this._m);

  final DemoMoney _m;

  /// What each request asked and was answered.
  final _answered = <String, ({String asked, InvoicePaymentTaken answer})>{};

  /// Records [payment], or answers its request again.
  Future<InvoicePaymentTaken> take(InvoicePaymentRequest payment) async {
    final asked = [
      payment.invoiceId,
      payment.amountCents,
      payment.method.wireName,
      payment.paidOn,
      payment.note,
    ].join('|');
    final before = _answered[payment.requestId];
    if (before != null) {
      if (before.asked != asked) {
        throw const Refusal(code: DkCode.dkg30, message: 'this request id was already used for a different request');
      }
      return before.answer.again();
    }
    final answer = await _record(payment, _payable(payment));
    _answered[payment.requestId] = (asked: asked, answer: answer);
    return answer;
  }

  /// The invoice [payment] is for, or the refusal of what cannot be recorded.
  Invoice _payable(InvoicePaymentRequest payment) {
    if (payment.amountCents <= 0) {
      throw const Refusal(code: DkCode.dkc07, message: 'amount must be positive', details: '{"reason": "not_positive"}');
    }
    final now = _m.clock();
    if (payment.paidOn?.isAfter(DateTime(now.year, now.month, now.day)) ?? false) {
      throw const Refusal(
        code: DkCode.dkc17,
        message: 'payment date is in the future',
        details: '{"reason": "paid_on_future"}',
      );
    }
    final invoice = _m.invoices
        .where((i) => i.id == payment.invoiceId && i.workspaceId == payment.workspaceId)
        .firstOrNull;
    if (invoice == null) throw const Refusal(code: DkCode.dkb02, message: 'unknown invoice');
    if (invoice.isVoided) throw const Refusal(code: DkCode.dki03, message: 'invoice is voided');
    if (invoice.isFolded) throw const Refusal(code: DkCode.dki04, message: 'invoice is settled');
    final match = _m.invoiceMatchesStore[invoice.id];
    if ((match?.pending ?? false) || match?.writeoffAt != null || demoStillDue(_m, invoice) <= 0) {
      throw const Refusal(code: DkCode.dki06, message: 'invoice already matched');
    }
    if (invoice.currency.toUpperCase() != _m.invoiceCommands.currency.toUpperCase()) {
      throw const Refusal(code: DkCode.dkc11, message: 'an invoice in another currency than the payment');
    }
    return invoice;
  }

  Future<InvoicePaymentTaken> _record(InvoicePaymentRequest payment, Invoice invoice) async {
    final now = _m.clock();
    final due = demoStillDue(_m, invoice);
    final part = min(due, payment.amountCents);
    final paidOn = payment.paidOn ?? DateTime(now.year, now.month, now.day);
    final note = payment.note.trim();
    final requests = _m.eventRepository;
    final event = WorkspaceEvent(
      id: 'evt-invoice-payment-${payment.requestId}',
      workspaceId: invoice.workspaceId,
      type: EventType.payment,
      action: EventAction.created,
      actorMemberId: requests?.respondingMemberId ?? '',
      subjectMemberId: invoice.memberId,
      payload: {
        'amount_cents': payment.amountCents,
        'note': note,
        'method': payment.method.wireName,
        'paid_on': isoDay(paidOn),
        'period': yearMonth(paidOn.year, paidOn.month),
        'allocation_mode': 'explicit',
      },
      status: EventStatus.pending,
      createdAt: now,
    );
    InvoicePaymentTaken answer({String? paymentId, String? waitingFor}) => InvoicePaymentTaken(
      invoiceId: invoice.id,
      paymentId: paymentId,
      state: waitingFor == null ? InvoicePaymentState.booked : InvoicePaymentState.waiting,
      waitingEventId: waitingFor,
      matchedCents: part,
      dueAfterCents: due - part,
      excessCents: payment.amountCents - part,
    );
    if (requests != null && requests.invoicePaymentWaits(event)) {
      if (_m.claims.values.any((ids) => ids.contains(invoice.id))) {
        throw const Refusal(code: DkCode.dkc06, message: 'the invoice is already in another payment');
      }
      requests.events.add(event);
      _m.claims[event.id] = [invoice.id];
      return answer(waitingFor: event.id);
    }
    requests?.events.add(event.copyWith(status: EventStatus.confirmed, decidedAt: now));
    final paymentId = 'ledger-${event.id}';
    _m.ledger.add(
      LedgerEntry(
        id: paymentId,
        memberId: invoice.memberId,
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: payment.amountCents,
        description: note,
        period: yearMonth(paidOn.year, paidOn.month),
        createdAt: now,
        occurredOn: paidOn,
        allocationMode: 'explicit',
      ),
    );
    await _m.invoiceCommands.matchInvoice(
      invoiceId: invoice.id,
      paymentLedgerId: paymentId,
      resolution: part == due ? MatchResolution.exact : MatchResolution.underAccepted,
      note: part < due && note.isEmpty ? 'Part of ${invoice.number}' : note,
      amountCents: part,
    );
    final match = [
      ?_m.invoiceMatchesStore[invoice.id],
      ...?_m.invoiceMatchPaymentsStore[invoice.id],
    ].where((p) => p.pending && p.paymentLedgerId == paymentId).firstOrNull;
    return answer(paymentId: paymentId, waitingFor: match == null ? null : match.eventId ?? '');
  }
}
