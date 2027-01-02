// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the rosters in memory, for the Demo and the tests: the state rules of 1097 (check in from booked,
// held or no-show; mark not come; bring a no-show back to booked; nothing once the session is completed; nobody is marked
// absent before the start; the same request answering the same), without the server's windows, which are settings; and
// 1178's late check-in (only a no-show of a completed session; one open request per place, which stays a no-show here:
// nobody decides in memory). #3635 -- a walk-in: booked into a session that has a place and checked in at once, a
// person already booked checked in on their own place.
import 'dart:convert' show jsonEncode;

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/roster_payment.dart';
import '../domain/session_booking_refusal.dart';
import '../domain/session_clients.dart';
import '../domain/session_leaders.dart';
import '../domain/session_roster.dart';
import '../domain/session_roster_refusal.dart';
import 'in_memory_place_payments.dart';
import 'roster_courses.dart';

class InMemorySessionRoster implements SessionRosterPort {
  /// [sessions] with their places; [mine] the ids of those the caller's practitioner gives; [now] the clock;
  /// [badgeHolder] who holds a badge at the door (the Demo's), null where nobody checks in at a door.
  InMemorySessionRoster({
    required List<SessionRoster> sessions,
    required this._mine,
    required this._now,
    this.badgeHolder,
    this.payments,
    this.tellsMoney,
  }) {
    for (final s in sessions) {
      _sessions[s.sessionId] = s;
    }
  }

  final Set<String> _mine;

  /// Says which practitioner the caller is, for the sessions that name their leaders; null where only [_mine] does.
  String? Function()? practitioner;

  /// The practitioner the caller is, null when they give no class.
  String? get practitionerId => practitioner?.call();

  /// The caller among the leaders of [sessionId]; null when they are none of them, or it names none.
  SessionLeader? _meIn(String sessionId) => switch (practitionerId) {
    null => null,
    final me => _read(sessionId)?.leaders.where((l) => l.practitionerId == me).firstOrNull,
  };

  /// Whether the caller leads [sessionId], as teacher or organiser: it is one of their own.
  bool leads(String sessionId) => _mine.contains(sessionId) || _meIn(sessionId) != null;

  /// Whether the caller teaches [sessionId]: its note and its people's records are a teacher's, not an organiser's.
  bool teaches(String sessionId) => _meIn(sessionId)?.teaches ?? _mine.contains(sessionId);

  /// What the classes cost and the people hold; null where a roster tells nobody what a place owes.
  final InMemoryPlacePayments? payments;

  /// The sessions of courses, whose places are kept with their course; null where no course is held.
  RosterCourses? courses;

  /// The session [sessionId] with its places, of a course or of a class; null when there is none.
  SessionRoster? _read(String sessionId) => courses?.rosterOf(sessionId) ?? _sessions[sessionId];

  /// Keeps [session] with its places where it is kept.
  void _keep(SessionRoster session) => courses?.rosterOf(session.sessionId) == null
      ? _sessions[session.sessionId] = session
      : courses!.keep(session);

  /// How long before its start the staff may check people in; null keeps no such rule.
  Duration? checkInOpens;

  /// Told of every client made by a walk-in or a booking at the desk, so that a search and the clients' list find them.
  void Function(SessionClient client)? onClientMade;

  /// When the check-in of [session] opens for the staff; its start less nothing where no rule is kept.
  DateTime opensAt(SessionRoster session) => session.startsAt.subtract(checkInOpens ?? Duration.zero);

  /// Whether the staff may check people in to [session] now.
  bool checkInOpen(SessionRoster session) => checkInOpens == null || !_now().isBefore(opensAt(session));

  /// Refuses a check-in to [session] before it opens, naming when it does.
  void _checkOpen(SessionRoster session) {
    if (checkInOpen(session)) return;
    throw PostgrestException(
      message: 'refused',
      code: DkCode.dko14,
      details: jsonEncode({
        'reason': SessionRosterRefusal.tooEarly.wire,
        'opens_at': opensAt(session).toUtc().toIso8601String(),
      }),
    );
  }

  /// Puts a booked place of [memberId], named [person], into [sessionId], paid by what they hold or left open.
  RosterPlace bookPlace(String sessionId, {required String bookingId, required String memberId, required String person}) {
    final session = _read(sessionId);
    if (session == null) throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire);
    final place = RosterPlace(
      bookingId: bookingId,
      memberId: memberId,
      person: person,
      state: RosterPlaceState.booked,
      payment: payments?.placeOf(sessionId, memberId),
    );
    _keep(session.withPlaces([...session.places, place]));
    return place;
  }

  /// Whether the reader is told what a place owes and what paid it, as the server decides from their rights; null tells.
  final bool Function()? tellsMoney;

  /// The member a badge belongs to, for the door check-in beside these rosters (InMemorySessionDoor); null resolves no
  /// badge, so every one is unknown.
  final String? Function(String badgeToken)? badgeHolder;
  final DateTime Function() _now;
  final Map<String, SessionRoster> _sessions = {};
  final Map<String, RosterAnswer> _answers = {};

  /// The request ids this port answered, for a test that proves a resend.
  int get answered => _answers.length;

  /// #5255 -- [sessionId] when the caller leads it, else null.
  SessionRoster? ownSession(String sessionId) => leads(sessionId) ? _read(sessionId) : null;

  /// The clock the rules read.
  DateTime now() => _now();

  /// #5253 -- [sessionId] of any practitioner, else null.
  SessionRoster? sessionOf(String sessionId) => _read(sessionId);

  /// Every session with its places as they stand; the door check-in looks for a person's place among them.
  Iterable<SessionRoster> get sessions => [..._sessions.values, ...?courses?.rosters];

  /// The place of [bookingId], with what would pay it now; null when no session holds it.
  RosterPlace? placeOf(String bookingId) =>
      sessions.expand((s) => s.places).where((p) => p.bookingId == bookingId).firstOrNull;

  /// Puts [place] where its booking stands.
  void replacePlace(RosterPlace place) => _put(_find(place.bookingId).$1, place);

  /// The attendance of [sessionId] closes, as the server's tick does: the session is completed and nothing moves in it.
  void close(String sessionId) {
    final s = _read(sessionId);
    if (s == null) return;
    _keep(
      SessionRoster(
        sessionId: s.sessionId,
        startsAt: s.startsAt,
        endsAt: s.endsAt,
        state: RosterSessionState.completed,
        service: s.service,
        practitioner: s.practitioner,
        room: s.room,
        capacity: s.capacity,
        closesAt: s.closesAt,
        places: s.places,
        leaders: s.leaders,
        waiting: s.waiting,
      ),
    );
  }

  @override
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = true,
  }) async {
    if (to.difference(from) > rosterDaySpan) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.span.wire);
    }
    return [
      for (final s in [
        ...sessions,
      ]..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
        if (!s.startsAt.isBefore(from) &&
            s.startsAt.isBefore(to) &&
            (!mine || leads(s.sessionId)))
          RosterDaySession(
            id: s.sessionId,
            startsAt: s.startsAt,
            endsAt: s.endsAt,
            state: s.state,
            service: s.service,
            practitioner: s.practitioner,
            room: s.room,
            capacity: s.capacity,
            booked: s.places.length,
            attended: s.places
                .where((p) => p.state == RosterPlaceState.attended)
                .length,
            leaders: s.leaders,
          ),
    ];
  }

  @override
  Future<SessionRoster> roster(String workspaceId, String sessionId) async => switch (_read(sessionId)) {
    null => throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire),
    final s when tellsMoney?.call() ?? true => s.withPlaces([for (final p in s.places) _withPassHeld(p, sessionId)]),
    final s => s.withPlaces([for (final p in s.places) p.withPayment(null)], courseOwed: const []),
  };

  /// [place] in [sessionId] saying whether its person holds what would pay it now: a pass sold meanwhile counts, when it
  /// covers that class.
  RosterPlace _withPassHeld(RosterPlace place, String sessionId) {
    final payment = place.payment;
    // no pass pays a course
    if (payment?.openMinor == null || payment?.course != null) return place;
    return place.withPayment(
      PlacePayment(
        currency: payment!.currency,
        openMinor: payment.openMinor,
        passHeld: payments?.holds(place.memberId, sessionId: sessionId) ?? payment.passHeld,
      ),
    );
  }

  /// Checks [bookingId] in; [via] is the path the place keeps (the roster, or the door when the door check-in calls
  /// it), so the roster shows how the person arrived.
  @override
  Future<RosterAnswer> checkIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    String via = 'roster',
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final (session, place) = _find(bookingId);
    if (session.closed) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.closed.wire);
    }
    _checkOpen(session);
    if (place.state == RosterPlaceState.attended) {
      return _answers[requestId] = RosterAnswer(
        bookingId: bookingId,
        state: place.state,
        checkedInAt: place.checkedInAt,
      );
    }
    if (!place.state.canCheckIn) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.notBooked.wire);
    }
    final at = _now();
    _put(
      session,
      place.withState(
        RosterPlaceState.attended,
        checkedInAt: at,
        via: via,
      ),
    );
    return _answers[requestId] = RosterAnswer(
      bookingId: bookingId,
      state: RosterPlaceState.attended,
      checkedInAt: at,
    );
  }

  @override
  Future<RosterAnswer> markAttendance(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required bool came,
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final (session, place) = _find(bookingId);
    if (session.closed) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.closed.wire);
    }
    if (_now().isBefore(session.startsAt)) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.tooEarly.wire);
    }
    final next = came ? RosterPlaceState.booked : RosterPlaceState.noShow;
    // the same state, or a person who came and "came": nothing changes
    final unchanged =
        place.state == next ||
        (came && place.state == RosterPlaceState.attended);
    if (!unchanged) {
      if (place.state == RosterPlaceState.unknown) {
        throw _refused(DkCode.dko14, SessionRosterRefusal.notBooked.wire);
      }
      _put(session, place.withState(next));
    }
    return _answers[requestId] = RosterAnswer(
      bookingId: bookingId,
      state: unchanged ? place.state : next,
    );
  }

  @override
  Future<RosterAnswer> reportLateCheckIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final (session, place) = _find(bookingId);
    if (place.state != RosterPlaceState.noShow) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.notNoShow.wire);
    }
    if (!session.closed) {
      throw _refused(DkCode.dko14, SessionRosterRefusal.notClosed.wire);
    }
    // asked again, the open request answers: the place stays a no-show until validators decide
    return _answers[requestId] = RosterAnswer(bookingId: bookingId, state: place.state, pending: true);
  }

  @override
  Future<RosterAnswer> walkIn(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final session = await roster(workspaceId, sessionId);
    if (session.closed) throw _refused(DkCode.dko14, SessionRosterRefusal.closed.wire);
    // refused before anything is booked, as the server undoes the booking with it
    _checkOpen(session);
    final memberId = switch (client) {
      ExistingClient(:final client) => client.memberId,
      NewClient() => 'walk-in-${_answers.length + 1}',
    };
    if (client case NewClient(:final name) when name.isEmpty) {
      throw _refused(DkCode.dko08, SessionBookingRefusal.clientName.wire);
    }
    final own = session.places.where((p) => p.memberId == memberId).firstOrNull;
    if (own == null && session.places.length >= session.capacity) {
      throw _refused(DkCode.dko08, SessionBookingRefusal.full.wire);
    }
    final place = own ??
        RosterPlace(
          bookingId: 'walk-in-booking-${_answers.length + 1}',
          memberId: memberId,
          person: client.display,
          state: RosterPlaceState.booked,
          payment: payments?.placeOf(sessionId, memberId),
        );
    if (own == null) _keep(session.withPlaces([...session.places, place]));
    if (client is NewClient) onClientMade?.call(SessionClient(memberId: memberId, name: client.display));
    final answer = await checkIn(workspaceId, requestId: '$requestId:in', bookingId: place.bookingId);
    return _answers[requestId] = RosterAnswer(
      bookingId: answer.bookingId,
      state: answer.state,
      checkedInAt: answer.checkedInAt,
    );
  }

  /// [session] with [owed] in place of what the same booking owed: an appointment cancelled late, settled.
  void replaceOwed(SessionRoster session, CourseOwed owed) => _keep(
    session.withPlaces(session.places, courseOwed: [
      for (final o in session.courseOwed)
        if (o.bookingId == owed.bookingId) owed else o,
    ]),
  );

  /// The place of [bookingId] taken off its session, as a cancelled booking leaves the server's roster; false when no
  /// session holds it (already cancelled, or unknown). The business's cancel sheet in memory calls it.
  bool dropPlace(String bookingId) {
    if (courses?.holds(bookingId) ?? false) {
      final held = placeOf(bookingId) != null;
      courses!.dropped(bookingId);
      return held;
    }
    if (placeOf(bookingId) case final p?) payments?.cancelled(p.memberId, p.payment);
    for (final s in sessions) {
      if (s.places.any((p) => p.bookingId == bookingId)) {
        _keep(
          s.withPlaces([
            for (final p in s.places)
              if (p.bookingId != bookingId) p,
          ]),
        );
        return true;
      }
    }
    return false;
  }

  (SessionRoster, RosterPlace) _find(String bookingId) {
    for (final s in sessions) {
      for (final p in s.places) {
        if (p.bookingId == bookingId) return (s, p);
      }
    }
    throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire);
  }

  void _put(SessionRoster session, RosterPlace place) =>
      _keep(
        session.withPlaces([
          for (final p in session.places)
            if (p.bookingId == place.bookingId) place else p,
        ]),
      );

  static RosterAnswer _replay(RosterAnswer a) => RosterAnswer(
    bookingId: a.bookingId,
    state: a.state,
    checkedInAt: a.checkedInAt,
    replayed: true,
    pending: a.pending,
  );

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(
        message: 'refused',
        code: code,
        details: '{"reason": "$reason"}',
      );
}
