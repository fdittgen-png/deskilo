// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the deposit of the Demo's appointments, as 1183 keeps it: a service's share of its price (its own, else the
// business's), invoiced only where the business's country invoices a deposit (its tax reference says so), refused
// before anything is written otherwise; refused too when the hold would outlast the free cancellation or the person
// already holds as many unpaid deposits as the business allows. Booked, the time is held for the hold's length and the
// deposit invoiced as one standalone line; paid in full, the appointment is booked; still unpaid when the hold ends,
// the invoice is credited in full, the booking cancelled and the time free again. Settled or lapsed when the
// appointments are next read, as the server's job and its settlement trigger do.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show creditableLines;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;

import '../../../features/money/domain/service_item.dart';
import '../../../features/money/domain/standalone_invoice.dart';
import '../../../features/sessions/domain/session_booking.dart';
import '../../../features/sessions/domain/session_booking_refusal.dart';
import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import '../../vat/tax_reference_active.dart';
import '../data/demo_money.dart';
import '../data/demo_sessions.dart' show DemoSessionBooking, demoSessionRefusal;
import '../demo_clock.dart' show demoDateOf;

/// A Demo appointment held while its deposit is paid.
typedef _Hold = ({String workspaceId, String sessionId, String bookingId, String memberId, String invoiceId, DateTime until});

class DemoAppointmentDeposits {
  DemoAppointmentDeposits(this._money, this._book, this._free);

  final DemoMoney _money;
  final DemoSessionBooking _book;

  /// Frees the time of an appointment whose hold lapsed.
  final void Function(String sessionId) _free;
  final List<_Hold> _holds = [];

  /// The deposit [service] asks of [memberId] for a time at [startsAt], in minor units (0: none); a deposit that
  /// cannot be asked is refused before anything is written.
  int depositFor(String workspaceId, ServiceItem service, {required String memberId, required DateTime startsAt}) {
    final percent = service.session.appointment.depositPercent ?? SettingDefaults.sessionsAppointmentDepositPercent;
    final amount = (service.priceCents * percent / 100).round();
    if (amount <= 0) return 0;
    final country = _money.standaloneInvoiceCommands.business?.workspaces
        .where((w) => w.id == workspaceId)
        .firstOrNull
        ?.countryCode;
    if (country == null || !ActiveTaxReference.isInstalled || !ActiveTaxReference.current.depositInvoiceSupported(country)) {
      throw _refused({'reason': SessionBookingRefusal.depositUnsupported.wire, 'missing': 'country'});
    }
    final deadline = startsAt.subtract(const Duration(hours: SettingDefaults.sessionsCancelDeadlineHours));
    if (_holdEnd().isAfter(deadline)) throw _refused({'reason': SessionBookingRefusal.depositTooLate.wire});
    const max = SettingDefaults.sessionsAppointmentMaxUnpaidDeposits;
    if (_holds.where((h) => h.memberId == memberId).length >= max) {
      throw _refused({'reason': SessionBookingRefusal.depositPending.wire, 'max': max});
    }
    return amount;
  }

  DateTime _holdEnd() => _money.clock().add(const Duration(minutes: SettingDefaults.sessionsAppointmentHoldMinutes));

  /// Holds [booking] of [sessionId] while its deposit of [amount] for [service] is paid: the deposit invoice issued to
  /// [memberId], the booking held. Answers the booking as the server does.
  Future<SessionBookingAnswer> hold(
    String workspaceId, {
    required String sessionId,
    required SessionBookingAnswer booking,
    required String memberId,
    required ServiceItem service,
    required int amount,
  }) async {
    final commands = _money.standaloneInvoiceCommands;
    final today = demoDateOf(_money.clock());
    final saved = await commands.saveDraft(
      workspaceId: workspaceId,
      draft: StandaloneDraft(subjectMemberId: memberId, serviceDate: today, dueOn: today, lines: [
        StandaloneLine(
          description: 'Acompte : ${service.name}',
          quantity: '1',
          unitCode: lineUnitPiece,
          unitLabel: 'pc',
          unEceCode: 'H87',
          unitPrice: minorToText(amount, commands.currency),
          grossPrice: true,
          serviceId: service.id,
          vatRateId: service.vatRateId,
        ),
      ]),
    );
    final issued = await commands.issue(
        workspaceId: workspaceId, draftId: saved.draftId, revision: saved.revision, requestId: 'deposit-${booking.bookingId}');
    final until = _holdEnd();
    _book.restate(booking.bookingId, SessionBookingState.held);
    _holds.add((workspaceId: workspaceId, sessionId: sessionId, bookingId: booking.bookingId, memberId: memberId,
        invoiceId: issued.invoiceId, until: until));
    return SessionBookingAnswer(
      bookingId: booking.bookingId,
      state: SessionBookingState.held,
      heldUntil: until,
      deposit: DepositDue(
          invoiceId: issued.invoiceId, number: issued.number ?? '', amountMinor: amount, currency: commands.currency),
    );
  }

  /// Each held appointment whose deposit invoice is paid in full is booked; each whose hold ended unpaid is credited,
  /// cancelled and freed.
  Future<void> follow() async {
    for (final h in [..._holds]) {
      final match = _money.invoiceMatchesStore[h.invoiceId];
      final invoice = _money.invoices.where((i) => i.id == h.invoiceId).firstOrNull;
      if (invoice != null && match != null && match.status == 'confirmed' && match.paidCents >= invoice.totalCents) {
        _book.restate(h.bookingId, SessionBookingState.booked);
        _holds.remove(h);
      } else if (!_money.clock().isBefore(h.until)) {
        if (invoice != null) {
          await _money.standaloneInvoiceCommands.issueCreditNote(
            workspaceId: h.workspaceId,
            invoiceId: h.invoiceId,
            requestId: 'deposit-lapse-${h.bookingId}',
            lines: [for (final c in creditableLines(invoice, _money.invoices)) (lineId: c.lineId, quantity: c.left.text)],
          );
        }
        _book.restate(h.bookingId, SessionBookingState.cancelled);
        _free(h.sessionId);
        _holds.remove(h);
      }
    }
  }

  static Exception _refused(Map<String, Object> detail) => demoSessionRefusal(DkCode.dko08, jsonEncode(detail));
}
