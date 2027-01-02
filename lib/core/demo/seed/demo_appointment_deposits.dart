// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the deposit of the Demo's appointments, as 1186 keeps it: a service's share of its price (its own, else the
// business's), invoiced only where the business's country invoices a deposit (its tax reference says so), refused
// before anything is written otherwise; refused too when the hold would outlast the free cancellation or the person
// already holds as many unpaid deposits as the business allows. Booked, the time is held for the hold's length and the
// deposit invoiced as one standalone line; paid in full, the appointment is booked; still unpaid when the hold ends,
// the invoice is credited in full, the booking cancelled and the time free again. Settled or lapsed when the
// appointments are next read, as the server's job and its settlement trigger do; what becomes of a paid deposit
// afterwards is [DemoDepositOutcomes]'. The booking itself is the caller's ([DemoAppointments]): its state is written in
// the book of sessions, and the caller is told when an appointment's time is freed.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show creditableLines;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries;

import '../../../features/sessions/domain/appointment_terms.dart';
import '../../codes/dk_code.dart';
import '../../documents/deposit_wording.dart';
import '../../settings/setting_defaults.g.dart';
import '../data/demo_money.dart';
import '../data/demo_sessions.dart' show DemoSessionBooking, demoSessionRefusal;
import '../data/money/demo_invoice_standing.dart' show demoPaidAnswer;
import '../data/money/standalone/demo_standalone_domain.dart';
import '../demo_clock.dart' show demoDateOf;
import '../demo_workspace_context.dart' show demoTaxReference;
import 'demo_deposit_outcomes.dart';
import 'demo_session_facts.dart' show demoNextFreeCount;

export 'demo_deposit_outcomes.dart' show DemoDepositOutcome, DepositAsked;

/// #3637 -- a service booked as an appointment, as the Demo reads it from its catalogue, its business defaults
/// filled in.
typedef DemoAppt = ({String id, String name, int minutes, String roomKind, bool online, int before, int after, int step,
    DepositAsked deposit});

/// The services of [ws] in [money]'s catalogue booked as appointments, each with its times and its deposit.
Future<List<DemoAppt>> demoAppointmentServices(DemoMoney money, String ws) async => [
  for (final s in await money.commercialTerms.fetchServices(ws))
    if (s.active && s.session.offeredAs?.wire == 'appointment' && (s.durationMinutes ?? 0) > 0)
      (id: s.id, name: s.name, minutes: s.durationMinutes!, roomKind: s.session.roomKind.trim().toLowerCase(),
       online: s.session.delivery?.wire == 'online',
       before: s.session.appointment.bufferBefore ?? SettingDefaults.sessionsAppointmentBufferBeforeMinutes,
       after: s.session.appointment.bufferAfter ?? SettingDefaults.sessionsAppointmentBufferAfterMinutes,
       step: s.session.appointment.step ?? SettingDefaults.sessionsAppointmentStepMinutes, deposit: (id: s.id,
       name: s.name, price: s.priceCents, percent: s.session.appointment.depositPercent, vatRateId: s.vatRateId)),
];

/// The next free times after [after], from its day on over the booking window, as a refusal names them: [freeOn] gives
/// one free time per start of a day.
List<Map<String, String>> demoNextFreeTimes(
    DateTime after, List<({String practitionerId, DateTime startsAt, DateTime endsAt})> Function(DateTime day) freeOn) {
  final out = <({String practitionerId, DateTime startsAt, DateTime endsAt})>[];
  final first = demoDateOf(after);
  for (var d = 0; d <= SettingDefaults.sessionsBookingOpensDays && out.length < demoNextFreeCount; d++) {
    out.addAll(freeOn(DateTime(first.year, first.month, first.day + d)).where((f) => f.startsAt.isAfter(after)));
  }
  return [
    for (final f in out.take(demoNextFreeCount))
      {'practitioner_id': f.practitionerId, 'starts_at': f.startsAt.toUtc().toIso8601String(),
       'ends_at': f.endsAt.toUtc().toIso8601String()},
  ];
}


/// A deposit asked and invoiced: until when the time is held, and the invoice to pay.
typedef DepositHeld = ({DateTime until, String invoiceId, String number, int amount, String currency});

/// Why a deposit is refused before anything is written, with the server's wire word.
enum DemoDepositRefusal {
  unsupported('deposit_unsupported'),
  tooLate('deposit_too_late'),
  pending('deposit_pending');

  const DemoDepositRefusal(this.wire);

  final String wire;
}

/// A Demo appointment held while its deposit is paid: its deposit, and until when it is held.
typedef _Hold = ({DemoDeposit deposit, DateTime until});

/// The deposits of the Demo's appointments, from the hold to what becomes of them; [DemoAppointments] asks for one on
/// booking, moves it with its appointment and has it followed whenever the appointments are read.
class DemoAppointmentDeposits {
  /// Over [_money]'s invoices and [book]'s bookings; [restate] writes a booking's state (by its wire word: `held`,
  /// `booked`, `cancelled`) in the book; [freed] gives an appointment's session time back once its hold lapsed or it
  /// was cancelled.
  DemoAppointmentDeposits(this._money, DemoSessionBooking book, {required this.restate, required this.freed})
      : outcomes = DemoDepositOutcomes(_money, book, freed: freed);

  final DemoMoney _money;

  /// Writes the state named by its wire word on a booking of the book.
  final void Function(String bookingId, String wire) restate;

  /// Called with the session of an appointment whose time is free again.
  final void Function(String sessionId) freed;

  /// What becomes of each deposit once it is paid.
  final DemoDepositOutcomes outcomes;
  final List<_Hold> _holds = [];

  /// How many unpaid deposits a person may hold at a time.
  int get maxUnpaid => SettingDefaults.sessionsAppointmentMaxUnpaidDeposits;

  /// The deposit [service] asks of [memberId] for a time at [startsAt], in minor units (0: none); refused before anything
  /// is written as the server refuses it (DKO08, the reason and the limit of unpaid deposits).
  int depositFor(String workspaceId, DepositAsked service, {required String memberId, required DateTime startsAt}) {
    final verdict = _verdict(workspaceId, service, memberId: memberId, startsAt: startsAt);
    if (verdict.refusal case final r?) {
      throw demoSessionRefusal(DkCode.dko08, jsonEncode({'reason': r.wire, 'max': maxUnpaid}));
    }
    return verdict.amount;
  }

  ({int amount, DemoDepositRefusal? refusal}) _verdict(String workspaceId, DepositAsked service,
      {required String memberId, required DateTime startsAt}) {
    final percent = service.percent ?? SettingDefaults.sessionsAppointmentDepositPercent;
    final amount = (service.price * percent / 100).round();
    if (amount <= 0) return (amount: 0, refusal: null);
    final country = _money.standaloneInvoiceCommands.business?.workspaces
        .where((w) => w.id == workspaceId)
        .firstOrNull
        ?.countryCode;
    if (country == null || !demoTaxReference().depositInvoiceSupported(country)) {
      return (amount: amount, refusal: DemoDepositRefusal.unsupported);
    }
    final deadline = startsAt.subtract(const Duration(hours: SettingDefaults.sessionsCancelDeadlineHours));
    if (_holdEnd().isAfter(deadline)) return (amount: amount, refusal: DemoDepositRefusal.tooLate);
    if (_holds.where((h) => h.deposit.memberId == memberId).length >= maxUnpaid) {
      return (amount: amount, refusal: DemoDepositRefusal.pending);
    }
    return (amount: amount, refusal: null);
  }

  /// The country of the business [workspaceId], null while the Demo does not know it.
  String? _countryOf(String workspaceId) => _money.standaloneInvoiceCommands.business?.workspaces
      .where((w) => w.id == workspaceId)
      .firstOrNull
      ?.countryCode;

  /// Whether the invoices of [workspaceId] call a deposit arrhes, as its country's catalogue says.
  bool arrhesIn(String workspaceId) => demoTaxReference().depositIsArrhes(_countryOf(workspaceId) ?? '');

  /// What [service] costs if it is booked now, as `appointment_terms_v1` answers it: no deposit where none is invoiced.
  AppointmentTerms termsOf(String workspaceId, DepositAsked service) {
    final percent = service.percent ?? SettingDefaults.sessionsAppointmentDepositPercent;
    final supported = demoTaxReference().depositInvoiceSupported(_countryOf(workspaceId) ?? '');
    final amount = supported ? (service.price * percent / 100).round() : 0;
    return AppointmentTerms(
      priceMinor: service.price,
      currency: _money.standaloneInvoiceCommands.currency,
      depositMinor: amount,
      holdUntil: amount > 0 ? _holdEnd() : null,
      arrhes: arrhesIn(workspaceId),
    );
  }

  DateTime _holdEnd() => _money.clock().add(const Duration(minutes: SettingDefaults.sessionsAppointmentHoldMinutes));

  /// Holds [bookingId] of [sessionId] while its deposit of [amount] for [service] is paid: the deposit invoice issued to
  /// [memberId], the booking held.
  Future<DepositHeld> hold(
    String workspaceId, {
    required String sessionId,
    required String bookingId,
    required String memberId,
    required DepositAsked service,
    required int amount,
  }) async {
    final commands = _money.standaloneInvoiceCommands;
    final today = demoDateOf(_money.clock());
    final business = commands.business?.workspaces.where((w) => w.id == workspaceId).firstOrNull;
    final saved = await commands.saveDraft(
      workspaceId: workspaceId,
      draft: StandaloneDraft(subjectMemberId: memberId, serviceDate: today, dueOn: today, lines: [
        StandaloneLine(
          // named as the business's country names a deposit, in the language of the invoice
          description: depositLineLabel(service.name, language: commands.deposits.languageOf(workspaceId, memberId),
              arrhes: demoTaxReference().depositIsArrhes(business?.countryCode ?? '')),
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
        workspaceId: workspaceId, draftId: saved.draftId, revision: saved.revision, requestId: 'deposit-$bookingId');
    final until = _holdEnd();
    restate(bookingId, 'held');
    _holds.add((deposit: (workspaceId: workspaceId, sessionId: sessionId, bookingId: bookingId, memberId: memberId,
        invoiceId: issued.invoiceId, number: issued.number ?? '', amount: amount, service: service), until: until));
    return (until: until, invoiceId: issued.invoiceId, number: issued.number ?? '', amount: amount,
        currency: commands.currency);
  }

  /// #3637 -- the deposit of [bookingId], moved with its appointment to [sessionId] and [newBookingId]: unpaid, the same
  /// invoice held until the same moment, which is answered; paid, it waits for the new appointment as it did for the
  /// old one, and null is answered (nothing is held), as it is when none was asked.
  DateTime? moved(String bookingId, {required String sessionId, required String newBookingId}) {
    final h = _holds.where((h) => h.deposit.bookingId == bookingId).firstOrNull;
    if (h == null) {
      outcomes.moved(bookingId, sessionId: sessionId, newBookingId: newBookingId);
      return null;
    }
    final d = h.deposit;
    _holds
      ..remove(h)
      ..add((deposit: (workspaceId: d.workspaceId, sessionId: sessionId, bookingId: newBookingId,
          memberId: d.memberId, invoiceId: d.invoiceId, number: d.number, amount: d.amount, service: d.service),
          until: h.until));
    restate(newBookingId, 'held');
    return h.until;
  }

  /// Each held appointment whose deposit invoice is paid, on itself or in a collective invoice, is booked and its deposit
  /// handed to [outcomes]; each whose hold ended unpaid is credited, cancelled and freed. Then each paid deposit whose
  /// appointment is over or cancelled is concluded.
  Future<void> follow() async {
    for (final h in [..._holds]) {
      final d = h.deposit;
      final invoice = _money.invoices.where((i) => i.id == d.invoiceId).firstOrNull;
      // a rest that was given up books a pass or a place in a class, never an appointment
      if (invoice != null && demoPaidAnswer(_money, invoice).whole) {
        restate(d.bookingId, 'booked');
        _holds.remove(h);
        outcomes.paid(d);
      } else if (!_money.clock().isBefore(h.until)) {
        if (invoice != null) {
          await _money.standaloneInvoiceCommands.issueCreditNote(
            workspaceId: d.workspaceId,
            invoiceId: d.invoiceId,
            requestId: 'deposit-lapse-${d.bookingId}',
            lines: [
              for (final c in creditableLines(invoice, _money.invoices)) (lineId: c.lineId, quantity: c.left.text),
            ],
          );
        }
        restate(d.bookingId, 'cancelled');
        freed(d.sessionId);
        _holds.remove(h);
      }
    }
    await outcomes.follow();
  }
}
