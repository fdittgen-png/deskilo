// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hire of rooms kept in memory (the Demo's, and the tests'), over the reservations kept in memory: what a reservation
// for a practitioner's own work costs is taken from the rate card when it is made and kept with it, and a move asks again.
// The rules are the server's as far as a fake can hold them: refused without a price, a customer or the service it is
// invoiced as; cancelled free until the deadline, or until the start when the business made or last moved it; a deadline
// missed stays missed over the practitioner's own moves; a move by the business to no longer a time never costs more; and
// the price is read by its practitioner and by finance alone; whoever only issues invoices reads of a hired reservation its
// time, its practitioner and how its hire stands.
import 'dart:math' show min;

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' show Location;

import '../../../core/codes/dk_code.dart';
import '../../money/domain/price_units.dart' show PriceUnitRules, priceUnitsIn;
import '../../money/domain/space_rental.dart';
import '../../money/domain/standalone_invoice.dart' show StandaloneIssued;
import '../domain/session_room_hire.dart';
import '../domain/session_room_reservations.dart';
import 'in_memory_session_room_reservations.dart';

/// What the hire asks of the business it is kept for.
typedef RoomHireRules = ({String currency, int lateSharePercent, int cancelHours, Location location, bool hasService});

/// What is kept, whoever asks: the prices of each reservation (the one in force last), what is charged for it, and the
/// customer each practitioner is invoiced as.
class RoomHireStore {
  RoomHireStore({Map<String, String>? customers}) : customers = {...?customers};

  /// Member ids by practitioner id.
  final Map<String, String> customers;
  final Map<String, List<RoomHireTerms>> prices = {};
  final Map<String, RoomHireCharge> charges = {};

  /// The deadlines their practitioners missed before they moved the reservation themselves, by reservation.
  final Map<String, DateTime> missed = {};
}

/// Reads the rate cards of a business.
typedef RoomRates = Future<List<PriceRuleLine>> Function(String workspaceId);

/// Issues the invoice of [charge] for the room [roomId] hired at [terms] to the customer [memberId], once per [requestId].
typedef IssueRoomHire = Future<StandaloneIssued> Function(
  String workspaceId, {
  required String memberId,
  required String roomId,
  required RoomHireTerms terms,
  required RoomHireCharge charge,
  required String requestId,
});

/// The reservations of [reservations] with the price of each, under the server's rules as far as a fake can hold them.
class InMemorySessionRoomHire implements SessionRoomReservationPort, SessionRoomHirePort {
  InMemorySessionRoomHire({
    required this.reservations,
    required this.store,
    required this._caller,
    required this._finance,
    required this._lines,
    required this._rules,
    required this._now,
    this._issue,
    this._bills,
    this.employed,
  });

  final InMemorySessionRoomReservations reservations;
  final RoomHireStore store;
  final RoomCaller Function(String workspaceId) _caller;

  /// Whether the caller reads the business's money.
  final bool Function(String workspaceId) _finance;

  /// The business's rate cards.
  final RoomRates _lines;

  /// Null while the business hires out no room.
  final RoomHireRules? Function(String workspaceId) _rules;
  final DateTime Function() _now;

  /// Where the invoices are issued; null where nobody invoices.
  final IssueRoomHire? _issue;

  /// Whether the caller issues the business's invoices; nobody does when not given.
  final bool Function(String workspaceId)? _bills;

  /// Whether a practitioner is an employee of the business at a time: they are paid by it, and hire nothing. Nobody is when
  /// not given.
  bool Function(String workspaceId, String practitionerId, DateTime at)? employed;

  static PostgrestException _refused(String reason) =>
      PostgrestException(message: 'refused', code: DkCode.dko17, details: '{"reason": "$reason"}');

  /// The reservation [id] as it is kept.
  KeptRoomReservation? _held(String? id) =>
      reservations.store.kept.where((k) => k.details.reservationId == id).firstOrNull;

  bool _reads(String ws, String? practitionerId) =>
      _finance(ws) || (practitionerId != null && _caller(ws).practitionerId == practitionerId);

  /// The least that the rate card asks for [ask]: the lines of [practitionerId] alone when they have some, else the room's.
  Future<({PriceRuleLine line, int units, int amount})?> _price(RoomHireAsk ask, String practitionerId, RoomHireRules rules) async {
    final all = [
      for (final l in await _lines(ask.workspaceId))
        if (l.place.kind == RentalPlaceKind.sessionRoom && l.place.id == ask.roomId) l,
    ];
    final own = [for (final l in all) if (l.practitionerId == practitionerId) l];
    ({PriceRuleLine line, int units, int amount})? best;
    for (final l in own.isNotEmpty ? own : [for (final l in all) if (l.practitionerId == null) l]) {
      final units = priceUnitsIn(l.unit.wire, ask.from, ask.to, rules.location, const PriceUnitRules());
      if (units == null || units < l.fromUnits || units > (l.toUnits ?? units)) continue;
      final amount = l.mode == PriceLineMode.flat ? l.priceMinor : units * l.priceMinor;
      if (best == null || amount < best.amount) best = (line: l, units: units, amount: amount);
    }
    return best;
  }

  /// What [ask] is hired at by the caller, or null when nothing is owed; refused when it cannot be hired.
  Future<RoomHireTerms?> _terms(RoomHireAsk ask, RoomPurpose purpose, String? practitionerId) async {
    final rules = _rules(ask.workspaceId);
    if (rules == null || purpose != RoomPurpose.ownWork || practitionerId == null) return null;
    if (employed?.call(ask.workspaceId, practitionerId, ask.from) ?? false) return null;
    final byPractitioner = _caller(ask.workspaceId).practitionerId == practitionerId;
    final held = _held(ask.reservationId)?.details;
    final before = store.prices[ask.reservationId]?.lastOrNull;
    final noLonger = held != null && ask.to.difference(ask.from) <= held.endsAt.difference(held.startsAt);
    if (!byPractitioner && noLonger && before == null) return null;
    final price = await _price(ask, practitionerId, rules);
    if (price == null) throw _refused('no_hire_price');
    if (!store.customers.containsKey(practitionerId)) throw _refused('no_billing_customer');
    if (!rules.hasService) throw _refused('no_hire_service');
    // what the business shortens or only shifts never costs more than before
    final kept = !byPractitioner && noLonger && before != null && before.amountMinor < price.amount ? before : null;
    return RoomHireTerms(
      unit: kept?.unit ?? price.line.unit,
      mode: kept?.mode ?? price.line.mode,
      units: kept?.units ?? price.units,
      unitPriceMinor: kept?.unitPriceMinor ?? price.line.priceMinor,
      amountMinor: min(price.amount, kept?.amountMinor ?? price.amount),
      currency: rules.currency,
      cancelUntil: byPractitioner ? _deadline(ask, held, rules.cancelHours) : ask.from,
      lateSharePercent: rules.lateSharePercent,
    );
  }

  /// Until when a practitioner cancels what they [ask] for themselves without a share: [hours] before it starts, or the
  /// deadline of [held] they have missed already.
  DateTime _deadline(RoomHireAsk ask, RoomHoldDetails? held, int hours) {
    final deadline = ask.from.subtract(Duration(hours: hours));
    final missed = held == null ? null : _missedOf(held);
    return missed != null && missed.isBefore(deadline) ? missed : deadline;
  }

  /// The deadline of [held] when it has passed: its practitioner's own move does not give it back.
  DateTime? _missedOf(RoomHoldDetails held) {
    final until = store.prices[held.reservationId]?.lastOrNull?.cancelUntil;
    return store.missed[held.reservationId] ?? (until != null && _now().isAfter(until) ? until : null);
  }

  /// Whether [held] is hired: its practitioner then cancels it at any time before it starts, late for a share.
  bool hires(KeptRoomReservation held) => store.prices.containsKey(held.details.reservationId);

  /// What the caller owes for cancelling [held] now.
  int _due(String ws, KeptRoomReservation held) {
    final id = held.details.reservationId;
    final terms = store.prices[id]?.lastOrNull;
    if (terms == null || held.details.practitionerId != _caller(ws).practitionerId || !_now().isAfter(terms.cancelUntil)) return 0;
    if (held.details.state != RoomReservationState.reserved && !store.missed.containsKey(id)) return 0;
    return (terms.amountMinor * terms.lateSharePercent / 100).round();
  }

  @override
  Future<RoomHireQuote> quote(RoomHireAsk ask) async {
    final moved = _held(ask.reservationId);
    final who = moved == null ? ask.practitionerId ?? _caller(ask.workspaceId).practitionerId : moved.details.practitionerId;
    final same = moved != null && moved.roomId == ask.roomId && moved.details.startsAt.isAtSameMomentAs(ask.from) &&
        moved.details.endsAt.isAtSameMomentAs(ask.to);
    final terms = same
        ? store.prices[ask.reservationId]?.lastOrNull
        : await _terms(ask, moved?.details.purpose ?? RoomPurpose.ownWork, who);
    if (terms == null) return const RoomHireNothing();
    return _reads(ask.workspaceId, who) ? RoomHirePriced(terms) : const RoomHireHidden();
  }

  @override
  Future<RoomHireRecord> record(String workspaceId, String reservationId) async {
    final held = _held(reservationId);
    if (held == null || !_reads(workspaceId, held.details.practitionerId)) throw _refused('unknown');
    final prices = store.prices[reservationId] ?? const <RoomHireTerms>[];
    final live = held.details.state != RoomReservationState.cancelled && held.details.endsAt.isAfter(_now());
    return RoomHireRecord(
      terms: prices.lastOrNull,
      earlier: [for (final p in prices.reversed.skip(1)) p],
      charge: store.charges[reservationId],
      cancelNowMinor: live ? _due(workspaceId, held) : null,
    );
  }

  @override
  Future<Map<String, String>> customers(String workspaceId) async => {...store.customers};

  @override
  Future<void> linkCustomer(String workspaceId, String practitionerId, String? memberId) async =>
      memberId == null ? store.customers.remove(practitionerId) : store.customers[practitionerId] = memberId;

  /// The refusal of an invoice that lacks [fact].
  static PostgrestException _lacks(String fact) =>
      PostgrestException(message: 'invoice_essentials_missing', code: DkCode.dki01, details: fact);

  @override
  Future<StandaloneIssued> invoice(String workspaceId, {required String reservationId, required String requestId}) async {
    final held = _held(reservationId);
    if (held == null) throw _refused('unknown');
    final details = held.details;
    final terms = store.prices[reservationId]?.lastOrNull;
    final over = details.state == RoomReservationState.reserved && !details.endsAt.isAfter(_now());
    final charge = store.charges[reservationId] ??
        (terms != null && over ? RoomHireCharge(late: false, amountMinor: terms.amountMinor, currency: terms.currency) : null);
    if (terms == null || charge == null) throw _refused('hire_not_due');
    if (charge case RoomHireCharge(:final invoiceId?, :final invoiceNumber)) {
      return StandaloneIssued(invoiceId: invoiceId, number: invoiceNumber, replayed: true);
    }
    final rules = _rules(workspaceId);
    final memberId = store.customers[details.practitionerId];
    if (memberId == null) throw _lacks('unknown_subject');
    if (rules?.currency != charge.currency) throw _lacks('currency');
    final issue = _issue;
    if (issue == null || rules == null || !rules.hasService) throw _lacks('no_hire_service');
    final issued = await issue(workspaceId,
        memberId: memberId, roomId: held.roomId, terms: terms, charge: charge, requestId: requestId);
    store.charges[reservationId] = RoomHireCharge(
      late: charge.late,
      amountMinor: charge.amountMinor,
      currency: charge.currency,
      invoiceId: issued.invoiceId,
      invoiceNumber: issued.number,
    );
    return issued;
  }

  @override
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to}) async {
    final held = await reservations.holds(workspaceId, from: from, to: to);
    if (!(_bills?.call(workspaceId) ?? false) || _rules(workspaceId) == null) return held;
    return [for (final hold in held) if (hold.details == null) _toInvoice(workspaceId, hold) else hold];
  }

  /// [hold] with what whoever invoices its hire reads; as it is when it is not hired, or still waits for an approval.
  RoomHold _toInvoice(String workspaceId, RoomHold hold) {
    final details = reservations.store.kept
        .where((k) =>
            k.workspaceId == workspaceId &&
            k.roomId == hold.roomId &&
            k.details.state == RoomReservationState.reserved &&
            k.details.startsAt.isAtSameMomentAs(hold.heldFrom))
        .firstOrNull
        ?.details;
    if (details == null || !store.prices.containsKey(details.reservationId)) return hold;
    final charge = store.charges[details.reservationId];
    return RoomHold(
      roomId: hold.roomId,
      room: hold.room,
      heldFrom: hold.heldFrom,
      heldUntil: hold.heldUntil,
      mine: hold.mine,
      details: RoomHoldDetails(
        reservationId: details.reservationId,
        state: RoomReservationState.reserved,
        purpose: null,
        startsAt: details.startsAt,
        endsAt: details.endsAt,
        practitionerId: details.practitionerId,
        practitioner: details.practitioner,
        hire: charge?.invoiceId != null
            ? RoomHireState.invoiced
            : charge != null || !details.endsAt.isAfter(_now())
            ? RoomHireState.due
            : RoomHireState.toCome,
      ),
    );
  }

  @override
  Future<RoomReserveOptions> options(String workspaceId) => reservations.options(workspaceId);

  @override
  Future<List<RoomAvailability>> rooms(RoomCheck check) => reservations.rooms(check);

  @override
  Future<RoomReservationAnswer?> outcome(String workspaceId, String requestId) => reservations.outcome(workspaceId, requestId);

  @override
  Future<RoomReservationAnswer> reserve(
    String workspaceId, {
    required String requestId,
    required RoomReserveRequest request,
  }) async {
    final terms = await reservations.outcome(workspaceId, requestId) != null
        ? null
        : await _terms((
            workspaceId: workspaceId,
            roomId: request.roomId,
            from: request.startsAt,
            to: request.endsAt,
            practitionerId: request.practitionerId,
            reservationId: null,
          ), request.purpose, request.practitionerId ?? _caller(workspaceId).practitionerId);
    final answer = await reservations.reserve(workspaceId, requestId: requestId, request: request);
    if (terms != null) store.prices[answer.reservationId] = [terms];
    return answer;
  }

  @override
  Future<RoomReservationAnswer> move(
    String workspaceId, {
    required String requestId,
    required String reservationId,
    required String roomId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async {
    final held = _held(reservationId)?.details;
    final byPractitioner = held != null && held.practitionerId == _caller(workspaceId).practitionerId;
    final missed = held == null ? null : _missedOf(held);
    final terms = held == null || await reservations.outcome(workspaceId, requestId) != null
        ? null
        : await _terms((
            workspaceId: workspaceId,
            roomId: roomId,
            from: startsAt,
            to: endsAt,
            practitionerId: null,
            reservationId: reservationId,
          ), held.purpose ?? RoomPurpose.business, held.practitionerId);
    final answer = await reservations.move(workspaceId,
        requestId: requestId, reservationId: reservationId, roomId: roomId, startsAt: startsAt, endsAt: endsAt);
    if (terms != null) (store.prices[reservationId] ??= []).add(terms);
    byPractitioner && missed != null ? store.missed[reservationId] = missed : store.missed.remove(reservationId);
    return answer;
  }

  @override
  Future<RoomReservationAnswer> cancel(String workspaceId, {required String requestId, required String reservationId}) async {
    final held = _held(reservationId);
    final due = held == null || held.details.state == RoomReservationState.cancelled ? 0 : _due(workspaceId, held);
    final answer = await reservations.cancel(workspaceId, requestId: requestId, reservationId: reservationId);
    if (due > 0) {
      store.charges[reservationId] =
          RoomHireCharge(late: true, amountMinor: due, currency: store.prices[reservationId]!.last.currency);
    }
    return RoomReservationAnswer(
      reservationId: answer.reservationId,
      state: answer.state,
      sessionsLeft: answer.sessionsLeft,
      lateCharge: store.charges[reservationId]?.late ?? false,
    );
  }
}
