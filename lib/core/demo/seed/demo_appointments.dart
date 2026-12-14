// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the Demo's appointments over its session seed (demo_session_seed.dart): the free times of a service from its
// practitioners' hours and rooms, a booking held while its deposit is paid, and a booking moved to another free time.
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

/// A free time with the practitioner's place in the fixed order and the rooms free for it.
typedef _Free = ({FreeTime time, int rank, List<String?> rooms});
/// What an appointment of the Demo occupies: its practitioner, its room (none online) and its range, buffers included.
typedef _Held = ({String sessionId, String practitionerId, String? room, DateTime from, DateTime to, String bookingId,
    String serviceId, String memberId});

/// #3637 -- the Demo's appointments, as 1176 and 1186 keep them: a service's free times are the hours of each practitioner
/// who gives it (by name, then id) less what their appointments occupy, buffers included, on the service's step, with a
/// room of its kind free, inside the booking window; one per start for anyone. Booking one makes a session of one and
/// the booking in it, held while a deposit is paid; a time no longer free is refused with the next free times.
class DemoAppointments implements AppointmentPort {
  DemoAppointments(this._money, this._book);

  final DemoMoney _money;
  final DemoSessionBooking _book;
  final List<_Held> _held = [];
  final Map<String, AppointmentAnswer> _answers = {};
  late final deposits = DemoAppointmentDeposits(_money, held: (b) => _book.restate(b, SessionBookingState.held),
      paid: (b) => _book.restate(b, SessionBookingState.booked),
      lapsed: (b, s) => [_book.restate(b, SessionBookingState.cancelled), _held.removeWhere((h) => h.sessionId == s)]);

  Future<List<DemoAppt>> _services(String ws) => deposits.follow().then((_) => demoAppointmentServices(_money, ws));

  Future<DemoAppt?> _service(String ws, String id) async => (await _services(ws)).where((s) => s.id == id).firstOrNull;

  List<SessionPractitioner> _givers(String ws, String serviceId, String? practitionerId) => [
    for (final p in demoSessionPractitioners[ws] ?? const <SessionPractitioner>[])
      if (!p.retired && p.serviceIds.contains(serviceId) && (practitionerId == null || p.id == practitionerId)) p,
  ]..sort((a, b) => switch (compareNames(a.displayName, b.displayName)) { 0 => a.id.compareTo(b.id), final c => c });

  List<String?> _rooms(String ws, DemoAppt s) => s.online
      ? const [null]
      : [
          for (final r in (demoSessionRooms[ws] ?? const <SessionRoom>[]).toList()
            ..sort((a, b) => compareNames(a.name, b.name)))
            if (!r.retired && (s.roomKind.isEmpty || r.kind.trim().toLowerCase() == s.roomKind)) r.name,
        ];

  bool _clear(bool Function(_Held h) whose, DateTime from, DateTime to) =>
      !_held.any((h) => whose(h) && h.from.isBefore(to) && from.isBefore(h.to));

  /// The starts on the step inside [p]'s hours of [day], within the booking window.
  Iterable<DateTime> _starts(SessionPractitioner p, DemoAppt s, DateTime day) sync* {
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
  List<_Free> _free(String ws, DemoAppt s, String? practitionerId, DateTime day) {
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

  /// #3637 (1187) -- [bookingId] moved to [startsAt]: its old time given up first (given back when the new one is not
  /// free), a new session and booking, the deposit following it, held until the same moment while unpaid.
  @override
  Future<AppointmentAnswer> reschedule(String workspaceId, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final given = _held.where((h) => h.bookingId == bookingId).toList();
    final s = given.isEmpty ? null : await _service(workspaceId, given.first.serviceId);
    if (s == null) throw demoSessionRefusal(DkCode.dko09, jsonEncode({'reason': 'unknown'}));
    _held.removeWhere((h) => h.bookingId == bookingId);
    final p = await _place(workspaceId, requestId, s, practitionerId, startsAt, given.first.memberId,
        giveBack: () => _held.addAll(given));
    _book.restate(bookingId, SessionBookingState.cancelled);
    final until = deposits.moved(bookingId, sessionId: p.session, newBookingId: p.booking.bookingId);
    final booking = until == null ? p.booking
        : SessionBookingAnswer(bookingId: p.booking.bookingId, state: SessionBookingState.held, heldUntil: until);
    return _answers[requestId] = AppointmentAnswer(booking: booking, sessionId: p.session,
        practitionerId: p.time.practitionerId, startsAt: p.time.startsAt, endsAt: p.time.endsAt);
  }

  /// The session of one for [s] at [startsAt] and [memberId]'s booking in it; refused with the next free times, after
  /// [giveBack].
  Future<({String session, SessionBookingAnswer booking, FreeTime time})> _place(String ws, String requestId,
      DemoAppt s, String? practitionerId, DateTime startsAt, String memberId, {void Function()? giveBack}) async {
    final pick =
        _free(ws, s, practitionerId, demoDateOf(startsAt)).where((f) => f.time.startsAt == startsAt).firstOrNull;
    if (pick == null) {
      giveBack?.call();
      throw _refused({'reason': SessionBookingRefusal.taken.wire, 'next': _next(ws, s, practitionerId, startsAt)});
    }
    final t = pick.time;
    final session = BookableSession(id: 'demo-appointment-$requestId', serviceName: s.name, startsAt: t.startsAt,
        endsAt: t.endsAt, capacity: 1, roomName: pick.rooms.first ?? '', practitionerId: t.practitionerId,
        serviceId: s.id, appointment: true);
    _book.put(session);
    final booked = await _book.book(ws, requestId: requestId, sessionId: session.id, memberId: memberId);
    _held.add((sessionId: session.id, practitionerId: t.practitionerId, room: pick.rooms.first,
        from: t.startsAt.subtract(Duration(minutes: s.before)), to: t.endsAt.add(Duration(minutes: s.after)),
        bookingId: booked.bookingId, serviceId: s.id, memberId: memberId));
    return (session: session.id, booking: booked, time: t);
  }

  /// The next free times after [after], as a refusal names them.
  List<Map<String, String>> _next(String ws, DemoAppt s, String? practitionerId, DateTime after) => demoNextFreeTimes(
      after, (day) => [for (final f in _onePerStart(_free(ws, s, practitionerId, day)))
        (practitionerId: f.practitionerId, startsAt: f.startsAt, endsAt: f.endsAt)]);

  static AppointmentAnswer _replay(AppointmentAnswer a) => AppointmentAnswer(
      booking: DemoSessionBooking.replayed(a.booking),
      sessionId: a.sessionId, practitionerId: a.practitionerId, startsAt: a.startsAt, endsAt: a.endsAt);

  static Exception _refused(Map<String, Object> detail) => demoSessionRefusal(DkCode.dko08, jsonEncode(detail));
}
