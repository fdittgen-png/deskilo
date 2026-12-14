// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- the Demo's appointments: free times, booking, moving, and the deposits that follow them
// (demo_appointment_deposits.dart). Moved out of demo_session_seed.dart, which keeps the rooms and practitioners they read.
import 'dart:convert' show jsonEncode;

import '../../../features/sessions/providers/session_providers.dart';
import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import '../../text/collation.dart';
import '../data/demo_money.dart';
import '../data/demo_sessions.dart' show DemoSessionBooking, demoSessionRefusal;
import '../demo_clock.dart' show demoAt, demoDateOf;
import 'demo_appointment_deposits.dart';
import 'demo_session_seed.dart' show demoSessionPractitioners, demoSessionRooms;

/// #3637 -- a service booked as an appointment, as the Demo reads it from its catalogue, its business defaults filled in.
typedef _Appt = ({String id, String name, int minutes, String roomKind, bool online, int before, int after, int step,
    DepositAsked deposit});

/// A free time with the practitioner's place in the fixed order and the rooms free for it.
typedef _Free = ({FreeTime time, int rank, List<String?> rooms});
/// What an appointment of the Demo occupies: its practitioner, its room (none online) and its range, buffers included.
typedef _Held = ({String sessionId, String practitionerId, String? room, DateTime from, DateTime to});

/// #3637 -- the Demo's appointments, as 1176 and 1183 keep them: a service's free times are the hours of each practitioner
/// who gives it (by name, then id) less what their appointments occupy, buffers included, on the service's step, with a
/// room of its kind free, inside the booking window; one per start for anyone. Booking one makes a session of one and
/// the booking in it, held while a deposit is paid; a time no longer free is refused with the next free times.
class DemoAppointments implements AppointmentPort {
  DemoAppointments(this._money, this._book);

  final DemoMoney _money;
  final DemoSessionBooking _book;
  final List<_Held> _held = [];
  final Map<String, AppointmentAnswer> _answers = {};

  /// The service and the person of each booking made here, which a move reads.
  final Map<String, ({String serviceId, String memberId})> _mine = {};

  /// How many sessions of one were made: each new one is numbered after them (a moved one keeps its number).
  int _sessions = 0;
  late final deposits = DemoAppointmentDeposits(_money, held: (b) => _book.restate(b, SessionBookingState.held),
      paid: (b) => _book.restate(b, SessionBookingState.booked),
      lapsed: (b, s) => [_book.restate(b, SessionBookingState.cancelled), _held.removeWhere((h) => h.sessionId == s)]);

  Future<List<_Appt>> _services(String ws) async => [
    for (final s in await deposits.follow().then((_) => _money.commercialTerms.fetchServices(ws)))
      if (s.active && s.session.offeredAs?.wire == 'appointment' && (s.durationMinutes ?? 0) > 0)
        (id: s.id, name: s.name, minutes: s.durationMinutes!, roomKind: s.session.roomKind.trim().toLowerCase(),
         online: s.session.delivery?.wire == 'online',
         before: s.session.appointment.bufferBefore ?? SettingDefaults.sessionsAppointmentBufferBeforeMinutes,
         after: s.session.appointment.bufferAfter ?? SettingDefaults.sessionsAppointmentBufferAfterMinutes,
         step: s.session.appointment.step ?? SettingDefaults.sessionsAppointmentStepMinutes, deposit: (id: s.id,
         name: s.name, price: s.priceCents, percent: s.session.appointment.depositPercent, vatRateId: s.vatRateId)),
  ];


  Future<_Appt?> _service(String ws, String id) async => (await _services(ws)).where((s) => s.id == id).firstOrNull;

  List<SessionPractitioner> _givers(String ws, String serviceId, String? practitionerId) => [
    for (final p in demoSessionPractitioners[ws] ?? const <SessionPractitioner>[])
      if (!p.retired && p.serviceIds.contains(serviceId) && (practitionerId == null || p.id == practitionerId)) p,
  ]..sort((a, b) => switch (compareNames(a.displayName, b.displayName)) { 0 => a.id.compareTo(b.id), final c => c });

  List<String?> _rooms(String ws, _Appt s) => s.online
      ? const [null]
      : [
          for (final r in (demoSessionRooms[ws] ?? const <SessionRoom>[]).toList()
            ..sort((a, b) => compareNames(a.name, b.name)))
            if (!r.retired && (s.roomKind.isEmpty || r.kind.trim().toLowerCase() == s.roomKind)) r.name,
        ];

  bool _clear(bool Function(_Held h) whose, DateTime from, DateTime to) =>
      !_held.any((h) => whose(h) && h.from.isBefore(to) && from.isBefore(h.to));

  /// The starts on the step inside [p]'s hours of [day], within the booking window.
  Iterable<DateTime> _starts(SessionPractitioner p, _Appt s, DateTime day) sync* {
    final now = _money.clock();
    final latest = now.add(const Duration(days: SettingDefaults.sessionsBookingOpensDays));
    for (final h in p.hours.where((h) => h.weekday == day.weekday)) {
      for (var m = h.startMinute; m + s.minutes <= h.endMinute; m += s.step) {
        final start = demoAt(day.year, day.month, day.day, m ~/ 60, m % 60);
        if (!start.isBefore(now) && !start.isAfter(latest)) yield start;
      }
    }
  }

  /// Every free time of [s] on [day] for [practitionerId] or anyone, by start then the fixed order.
  List<_Free> _free(String ws, _Appt s, String? practitionerId, DateTime day) {
    final rooms = _rooms(ws, s);
    final givers = _givers(ws, s.id, practitionerId);
    final out = <_Free>[];
    for (var rank = 0; rank < givers.length; rank++) {
      final p = givers[rank];
      for (final start in _starts(p, s, day)) {
        final from = start.subtract(Duration(minutes: s.before));
        final to = start.add(Duration(minutes: s.minutes + s.after));
        final free = [for (final r in rooms) if (r == null || _clear((x) => x.room == r, from, to)) r];
        if (free.isEmpty || !_clear((x) => x.practitionerId == p.id, from, to)) continue;
        final time = FreeTime(practitionerId: p.id, startsAt: start, endsAt: start.add(Duration(minutes: s.minutes)));
        out.add((time: time, rank: rank, rooms: free));
      }
    }
    return out
      ..sort((a, b) => switch (a.time.startsAt.compareTo(b.time.startsAt)) { 0 => a.rank - b.rank, final c => c });
  }

  static List<FreeTime> _onePerStart(Iterable<_Free> all) {
    final seen = <DateTime>{};
    return [for (final f in all) if (seen.add(f.time.startsAt)) f.time];
  }

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => [
    for (final s in (await _services(workspaceId))..sort((a, b) => compareNames(a.name, b.name)))
      AppointmentService(id: s.id, name: s.name, durationMinutes: s.minutes, practitioners: [
        for (final p in _givers(workspaceId, s.id, null))
          if (p.publicConsent) AppointmentPractitioner(id: p.id, name: p.displayName),
      ]),
  ];

  @override
  Future<List<FreeTime>> freeTimes(String workspaceId,
      {required String serviceId, String? practitionerId, required DateTime day}) async {
    final s = await _service(workspaceId, serviceId);
    return s == null ? const [] : _onePerStart(_free(workspaceId, s, practitionerId, day));
  }

  @override
  Future<AppointmentAnswer> book(String workspaceId, {required String requestId, required String serviceId,
      String? practitionerId, required DateTime startsAt, required String memberId}) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final s = await _service(workspaceId, serviceId);
    if (s == null) throw _refused({'reason': SessionBookingRefusal.notBookable.wire});
    final deposit = deposits.depositFor(workspaceId, s.deposit, memberId: memberId, startsAt: startsAt);
    final (session: session, booking: booked, time: t) =
        await _place(workspaceId, requestId, s, practitionerId, startsAt, memberId);
    final held = deposit == 0 ? null : await deposits.hold(workspaceId, sessionId: session,
        bookingId: booked.bookingId, memberId: memberId, service: s.deposit, amount: deposit);
    final booking = held == null ? booked : SessionBookingAnswer(bookingId: booked.bookingId, heldUntil: held.until,
        state: SessionBookingState.held, deposit: DepositDue(invoiceId: held.invoiceId, number: held.number,
            amountMinor: held.amount, currency: held.currency));
    return _answers[requestId] = AppointmentAnswer(booking: booking, sessionId: session,
        practitionerId: t.practitionerId, startsAt: t.startsAt, endsAt: t.endsAt);
  }

  /// #3637 (1185) -- the appointment [bookingId] moved to [startsAt]: the old time given up first (a refusal gives it
  /// back), a new session and booking, the deposit following it, held until the same moment while unpaid.
  @override
  Future<AppointmentAnswer> reschedule(String workspaceId, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final old = _answers.values.where((a) => a.booking.bookingId == bookingId).lastOrNull;
    final mine = _mine[bookingId];
    final s = mine == null ? null : await _service(workspaceId, mine.serviceId);
    if (old == null || mine == null || s == null) throw demoSessionRefusal(DkCode.dko09, jsonEncode({'reason': 'unknown'}));
    final given = _held.where((h) => h.sessionId == old.sessionId).toList();
    _held.removeWhere((h) => h.sessionId == old.sessionId);
    final ({String session, SessionBookingAnswer booking, FreeTime time}) placed;
    try {
      placed = await _place(workspaceId, requestId, s, practitionerId, startsAt, mine.memberId);
    } on Object {
      // trace-exempt: the old time is given back and the refusal passes on as the server's would.
      _held.addAll(given);
      rethrow;
    }
    _book.restate(bookingId, SessionBookingState.cancelled);
    final until = deposits.moved(bookingId, sessionId: placed.session, newBookingId: placed.booking.bookingId);
    final booking = until == null ? placed.booking : SessionBookingAnswer(bookingId: placed.booking.bookingId,
        state: SessionBookingState.held, heldUntil: until);
    return _answers[requestId] = AppointmentAnswer(booking: booking, sessionId: placed.session,
        practitionerId: placed.time.practitionerId, startsAt: placed.time.startsAt, endsAt: placed.time.endsAt);
  }

  /// The session of one for [s] at [startsAt] and [memberId]'s booking in it; refused with the next free times.
  Future<({String session, SessionBookingAnswer booking, FreeTime time})> _place(String ws, String requestId, _Appt s,
      String? practitionerId, DateTime startsAt, String memberId) async {
    final pick = _free(ws, s, practitionerId, demoDateOf(startsAt)).where((f) => f.time.startsAt == startsAt).firstOrNull;
    if (pick == null) {
      throw _refused({'reason': SessionBookingRefusal.taken.wire, 'next': _next(ws, s, practitionerId, startsAt)});
    }
    final t = pick.time;
    final session = BookableSession(
        id: 'demo-appointment-${++_sessions}', serviceName: s.name, startsAt: t.startsAt, endsAt: t.endsAt,
        capacity: 1, roomName: pick.rooms.first ?? '', practitionerId: t.practitionerId, serviceId: s.id, appointment: true);
    _book.put(session);
    final booked = await _book.book(ws, requestId: requestId, sessionId: session.id, memberId: memberId);
    _mine[booked.bookingId] = (serviceId: s.id, memberId: memberId);
    _held.add((sessionId: session.id, practitionerId: t.practitionerId, room: pick.rooms.first,
        from: t.startsAt.subtract(Duration(minutes: s.before)), to: t.endsAt.add(Duration(minutes: s.after))));
    return (session: session.id, booking: booked, time: t);
  }

  /// The next free times after [after], from its day on over the booking window, as a refusal names them.
  List<Map<String, String>> _next(String ws, _Appt s, String? practitionerId, DateTime after) {
    final out = <FreeTime>[];
    final first = demoDateOf(after);
    for (var d = 0; d <= SettingDefaults.sessionsBookingOpensDays && out.length < _nextCount; d++) {
      final day = DateTime(first.year, first.month, first.day + d);
      out.addAll(_onePerStart(_free(ws, s, practitionerId, day)).where((f) => f.startsAt.isAfter(after)));
    }
    return [
      for (final f in out.take(_nextCount))
        {'practitioner_id': f.practitionerId, 'starts_at': f.startsAt.toUtc().toIso8601String(),
         'ends_at': f.endsAt.toUtc().toIso8601String()},
    ];
  }

  static AppointmentAnswer _replay(AppointmentAnswer a) => AppointmentAnswer(
      booking: SessionBookingAnswer(bookingId: a.booking.bookingId, state: a.booking.state, replayed: true,
          heldUntil: a.booking.heldUntil, deposit: a.booking.deposit),
      sessionId: a.sessionId, practitionerId: a.practitionerId, startsAt: a.startsAt, endsAt: a.endsAt);

  static Exception _refused(Map<String, Object> detail) => demoSessionRefusal(DkCode.dko08, jsonEncode(detail));
}

/// How many next free times a refusal names (as 1176's session_next_free_times is asked for).
const _nextCount = 5;
