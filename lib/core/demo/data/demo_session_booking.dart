// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- the Demo's session bookings, as 1078 keeps them: the next two weeks of the reference business's
// classes, a place per booking up to the class's size, a waiting list behind it, a freed place going to the first person
// waiting, a cancellation after the deadline marked late, and the same request answering the same booking. Whoever reads
// their bookings the first time finds each state once: booked, waiting, a place given to them from the list, cancelled in
// time and cancelled late.
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';

/// Hours before a class its booking is cancelled in time (the default of `sessions.cancel_deadline_hours`).
const _cancelHours = 12;

class DemoSessionBooking implements SessionBookingPort {
  DemoSessionBooking(DateTime Function() now) : _now = now {
    final day = DateTime(_now().year, _now().month, _now().day);
    for (var d = 1; d <= 14; d++) {
      final date = day.add(Duration(days: d));
      _session('yoga-$d', 'Yoga flow', date.add(const Duration(hours: 9)), 12, taken: 4 + d % 5);
      _session('pilates-$d', 'Pilates', date.add(const Duration(hours: 18)), 6, taken: 6, waiting: d % 3);
      if (d.isEven) _session('barre-$d', 'Barre', date.add(const Duration(hours: 12, minutes: 30)), 8, taken: 2);
    }
  }

  final DateTime Function() _now;
  final Map<String, BookableSession> _sessions = {};
  final List<({MySessionBooking booking, String memberId})> _bookings = [];
  final Map<String, SessionBookingAnswer> _answers = {};
  final Set<String> _seeded = {};
  int _next = 0;

  void _session(String id, String name, DateTime start, int capacity, {int taken = 0, int waiting = 0}) {
    _put(BookableSession(
      id: 'demo-session-$id',
      serviceName: name,
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
      capacity: capacity,
      taken: taken,
      waiting: waiting,
    ));
  }

  BookableSession _of(String sessionId) => _sessions[sessionId] ?? (throw _refused(DkCode.dko08, 'not_bookable'));

  void _put(BookableSession s) => _sessions[s.id] = s;

  /// Each state once for [memberId], the first time their bookings are read.
  void _seed(String memberId) {
    if (!_seeded.add(memberId)) return;
    void keep(String session, SessionBookingState state, {int? position, bool late = false, DateTime? deadline}) =>
        _bookings.add((
          memberId: memberId,
          booking: MySessionBooking(
            id: 'demo-booking-${++_next}',
            sessionId: 'demo-session-$session',
            state: state,
            waitingPosition: position,
            cancelDeadline: deadline ?? _of('demo-session-$session').startsAt.subtract(const Duration(hours: _cancelHours)),
            cancelledLate: late,
          ),
        ));
    keep('yoga-2', SessionBookingState.booked);
    keep('pilates-3', SessionBookingState.waiting, position: 1);
    // given to them from the waiting list when someone cancelled
    keep('pilates-5', SessionBookingState.booked);
    keep('barre-4', SessionBookingState.cancelled);
    keep('yoga-1', SessionBookingState.cancelled, late: true);
  }

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) async => [
    for (final s in _sessions.values.toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
      if (!s.startsAt.isBefore(from) && s.startsAt.isBefore(to)) s,
  ];

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) async {
    _seed(memberId);
    return [
      for (final b in _bookings.reversed)
        if (b.memberId == memberId) b.booking,
    ];
  }

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    _seed(memberId);
    final s = _of(sessionId);
    final mine = _bookings.where((b) => b.memberId == memberId && b.booking.sessionId == sessionId).map((b) => b.booking);
    if (mine.any((b) => b.state.holdsPlace || b.state == SessionBookingState.waiting)) {
      throw _refused(DkCode.dko08, 'clash');
    }
    final full = s.placesLeft == 0;
    final booking = MySessionBooking(
      id: 'demo-booking-${++_next}',
      sessionId: sessionId,
      state: full ? SessionBookingState.waiting : SessionBookingState.booked,
      waitingPosition: full ? s.waiting + 1 : null,
      cancelDeadline: s.startsAt.subtract(const Duration(hours: _cancelHours)),
    );
    _bookings.add((memberId: memberId, booking: booking));
    _put(full ? s.withPlaces(taken: s.taken, waiting: s.waiting + 1) : s.withPlaces(taken: s.taken + 1, waiting: s.waiting));
    return _answers[requestId] = SessionBookingAnswer(
      bookingId: booking.id,
      state: booking.state,
      waitingPosition: booking.waitingPosition,
    );
  }

  @override
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId}) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final i = _bookings.indexWhere((b) => b.booking.id == bookingId);
    if (i < 0) throw _refused(DkCode.dko09, 'unknown');
    final (:booking, :memberId) = _bookings[i];
    final late = booking.lateAt(_now());
    if (booking.state != SessionBookingState.cancelled) {
      final s = _of(booking.sessionId);
      // a freed place goes to the first person waiting (the Demo counts the others, it does not name them)
      _put(booking.state.holdsPlace
          ? s.withPlaces(taken: s.waiting > 0 ? s.taken : s.taken - 1, waiting: s.waiting > 0 ? s.waiting - 1 : 0)
          : s.withPlaces(taken: s.taken, waiting: s.waiting > 0 ? s.waiting - 1 : 0));
      _bookings[i] = (
        memberId: memberId,
        booking: MySessionBooking(
          id: booking.id,
          sessionId: booking.sessionId,
          state: SessionBookingState.cancelled,
          cancelDeadline: booking.cancelDeadline,
          cancelledLate: late,
        ),
      );
    }
    return _answers[requestId] = SessionBookingAnswer(bookingId: bookingId, state: SessionBookingState.cancelled, late: late);
  }

  static SessionBookingAnswer _replay(SessionBookingAnswer a) => SessionBookingAnswer(
    bookingId: a.bookingId,
    state: a.state,
    waitingPosition: a.waitingPosition,
    late: a.late,
    replayed: true,
  );

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'refused', code: code, details: '{"reason": "$reason"}');
}

final _books = Expando<DemoSessionBooking>('demo session bookings');

/// The bookings of one Demo business ([owner], its money): one book for the session, on the Demo's clock.
DemoSessionBooking demoSessionBookingOf(Object owner, DateTime Function() now) =>
    _books[owner] ??= DemoSessionBooking(now);
