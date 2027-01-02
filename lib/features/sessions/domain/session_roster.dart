// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- a class roster with check-in: the sessions of a day, the people booked into one and who came, and
// the port the app and the Demo answer it through (1097). The server decides every rule (the window, the close, who may);
// nothing here judges a check-in.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'roster_payment.dart';
import 'session_clients.dart' show ClientChoice;
import 'session_leaders.dart';

/// The longest span a day list covers, as the server allows (session_my_day_v1).
const Duration rosterDaySpan = Duration(days: 14);

/// The state of one place of a session (1097). [unknown] answers a state this app does not know.
enum RosterPlaceState {
  booked('booked'),
  held('held'),
  attended('attended'),
  noShow('no_show'),
  unknown('');

  const RosterPlaceState(this.wire);

  final String wire;

  static RosterPlaceState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ??
      unknown;

  /// The person may be checked in from this state.
  bool get canCheckIn => this == booked || this == held || this == noShow;

  /// The person may be marked as not come from this state.
  bool get canMarkAbsent => this == booked || this == attended;
}

/// How a person was checked in (1097's `checked_in_via`); [unknown] answers a path this app does not know, or none.
enum RosterCheckInPath {
  roster('roster'),
  me('me'),
  door('door'),
  unknown('');

  const RosterCheckInPath(this.wire);

  final String wire;

  static RosterCheckInPath of(String? wire) =>
      values.where((p) => p != unknown && p.wire == wire).firstOrNull ??
      unknown;
}

/// Whether the session's attendance is still open ('scheduled') or closed ('completed').
enum RosterSessionState {
  scheduled('scheduled'),
  completed('completed'),
  unknown('');

  const RosterSessionState(this.wire);

  final String wire;

  static RosterSessionState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ??
      unknown;
}

/// A session of a day, as `session_my_day_v1` lists it.
@immutable
class RosterDaySession {
  const RosterDaySession({
    required this.id,
    required this.startsAt,
    required this.endsAt,
    required this.state,
    required this.service,
    required this.practitioner,
    required this.capacity,
    required this.booked,
    required this.attended,
    this.room,
    this.leaders = const [],
  });

  factory RosterDaySession.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_my_day_v1');
    return RosterDaySession(
      id: r.string('session_id'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
      state: RosterSessionState.of(r.stringOrNull('state')),
      service: r.stringOr('service'),
      practitioner: r.stringOr('practitioner'),
      room: r.stringOrNull('room'),
      capacity: r.intOrNull('capacity') ?? 0,
      booked: r.intOrNull('booked') ?? 0,
      attended: r.intOrNull('attended') ?? 0,
      leaders: sessionLeadersOf(r),
    );
  }

  final String id;
  final DateTime startsAt;
  final DateTime endsAt;
  final RosterSessionState state;
  final String service;
  final String practitioner;
  final String? room;
  final int capacity;
  final int booked;
  final int attended;

  /// Who leads the session, in their order, each with their role; empty from a server that names the [practitioner] alone.
  final List<SessionLeader> leaders;
}

/// One person's place in a session.
@immutable
class RosterPlace {
  const RosterPlace({
    required this.bookingId,
    required this.memberId,
    required this.person,
    required this.state,
    this.checkedInAt,
    this.checkedInVia,
    this.payment,
  });

  factory RosterPlace.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_roster_v1.places');
    return RosterPlace(
      bookingId: r.string('booking_id'),
      memberId: r.string('member_id'),
      person: r.stringOr('person'),
      state: RosterPlaceState.of(r.stringOrNull('state')),
      checkedInAt: r.dateTimeOrNull('checked_in_at'),
      checkedInVia: r.stringOrNull('checked_in_via'),
      payment: PlacePayment.of(r),
    );
  }

  final String bookingId;
  final String memberId;
  final String person;
  final RosterPlaceState state;
  final DateTime? checkedInAt;

  /// 'roster', 'me' or 'door'; null when not checked in.
  final String? checkedInVia;

  /// What the place owes and what paid it; null when the roster does not tell this reader.
  final PlacePayment? payment;

  /// [checkedInVia], decoded.
  RosterCheckInPath get path => RosterCheckInPath.of(checkedInVia);

  RosterPlace withState(
    RosterPlaceState next, {
    DateTime? checkedInAt,
    String? via,
  }) => RosterPlace(
    bookingId: bookingId,
    memberId: memberId,
    person: person,
    state: next,
    checkedInAt: next == RosterPlaceState.attended ? checkedInAt : null,
    checkedInVia: next == RosterPlaceState.attended ? via : null,
    payment: payment,
  );

  /// The same place with [next] as its payment, null for a reader who is not told.
  RosterPlace withPayment(PlacePayment? next) => RosterPlace(
    bookingId: bookingId,
    memberId: memberId,
    person: person,
    state: state,
    checkedInAt: checkedInAt,
    checkedInVia: checkedInVia,
    payment: next,
  );
}

/// Somebody without a place who asked for one: they wait, or a freed place is offered to them for a while.
@immutable
class RosterWaiting {
  const RosterWaiting({
    required this.bookingId,
    required this.memberId,
    required this.person,
    this.position,
    this.offeredUntil,
  });

  factory RosterWaiting.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_roster_v1.waiting');
    return RosterWaiting(
      bookingId: r.string('booking_id'),
      memberId: r.string('member_id'),
      person: r.stringOr('person'),
      position: r.intOrNull('position'),
      offeredUntil: r.dateTimeOrNull('offered_until'),
    );
  }

  final String bookingId;
  final String memberId;
  final String person;

  /// Their number in the line; null for who has an offer.
  final int? position;

  /// How long a freed place is theirs to take; null while they wait.
  final DateTime? offeredUntil;

  /// A freed place is held for them.
  bool get offered => offeredUntil != null;
}

/// A session with the people booked into it (`session_roster_v1`).
@immutable
class SessionRoster {
  const SessionRoster({
    required this.sessionId,
    required this.startsAt,
    required this.endsAt,
    required this.state,
    required this.service,
    required this.practitioner,
    required this.capacity,
    required this.places,
    this.room,
    this.closesAt,
    this.courseOwed = const [],
    this.leaders = const [],
    this.waiting = const [],
  });

  factory SessionRoster.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_roster_v1');
    return SessionRoster(
      sessionId: r.string('session_id'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
      state: RosterSessionState.of(r.stringOrNull('state')),
      service: r.stringOr('service'),
      practitioner: r.stringOr('practitioner'),
      room: r.stringOrNull('room'),
      capacity: r.intOrNull('capacity') ?? 0,
      closesAt: r.dateTimeOrNull('closes_at'),
      places: [for (final p in r.list('places')) RosterPlace.fromJson(p)],
      // left out for a reader who is not told what is owed, and while nobody owes a course they gave up
      courseOwed: [
        if (r.json.containsKey('course_owed'))
          for (final o in r.list('course_owed')) CourseOwed.fromJson(o),
        if (r.json.containsKey('cancelled_owed'))
          for (final o in r.list('cancelled_owed')) CourseOwed.fromJson(o),
      ],
      leaders: sessionLeadersOf(r),
      // a server before 1593 does not say who waits
      waiting: [
        if (r.json.containsKey('waiting'))
          for (final w in r.list('waiting')) RosterWaiting.fromJson(w),
      ],
    );
  }

  final String sessionId;
  final DateTime startsAt;
  final DateTime endsAt;
  final RosterSessionState state;
  final String service;
  final String practitioner;
  final String? room;
  final int capacity;

  /// Who leads the session, in their order, each with their role; empty from a server that names the [practitioner] alone.
  final List<SessionLeader> leaders;

  /// When the attendance closes; null when the server did not say.
  final DateTime? closesAt;
  final List<RosterPlace> places;

  /// Who waits for a place, first whoever a freed one is offered to, then the line in its order.
  final List<RosterWaiting> waiting;

  /// The people a freed place is held for, by member.
  Set<String> get heldFor => {for (final w in waiting) if (w.offered) w.memberId};

  /// The places that owe the class, as far as the roster tells this reader.
  Iterable<RosterPlace> get openPlaces => places.where((p) => p.payment?.openMinor != null);

  /// The courses given up and still owed whose first session this is, and the late cancellation of an appointment that
  /// costs something ([CourseOwed.lateAppointment]), until it is charged and after.
  final List<CourseOwed> courseOwed;

  /// Everything that can be settled from this roster: the open places, a place of a course standing for the whole course,
  /// and the courses given up that are still owed.
  List<PlacePayment> get openPayments => [
    for (final p in openPlaces) p.payment!,
    for (final o in courseOwed)
      if (o.payment.openMinor != null) o.payment,
  ];

  /// Attendance is closed: nobody is checked in or marked any more.
  bool get closed => state == RosterSessionState.completed;

  /// The same session with [next] as its places, and [courseOwed] and [waiting] when they change too.
  SessionRoster withPlaces(List<RosterPlace> next, {List<CourseOwed>? courseOwed, List<RosterWaiting>? waiting}) => SessionRoster(
    sessionId: sessionId,
    startsAt: startsAt,
    endsAt: endsAt,
    state: state,
    service: service,
    practitioner: practitioner,
    room: room,
    capacity: capacity,
    closesAt: closesAt,
    places: next,
    courseOwed: courseOwed ?? this.courseOwed,
    leaders: leaders,
    waiting: waiting ?? this.waiting,
  );
}

/// The answer of a check-in or an attendance mark. [replayed] when the same request was answered before; [pending] when
/// a late check-in was sent for review (the place stays as it is until validators decide).
@immutable
class RosterAnswer {
  const RosterAnswer({
    required this.bookingId,
    required this.state,
    this.checkedInAt,
    this.replayed = false,
    this.pending = false,
  });

  factory RosterAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_roster_answer');
    return RosterAnswer(
      bookingId: r.string('booking_id'),
      state: RosterPlaceState.of(r.stringOrNull('state')),
      checkedInAt: r.dateTimeOrNull('checked_in_at'),
      replayed: r.boolOr('replayed', fallback: false),
      pending: r.boolOr('pending', fallback: false),
    );
  }

  final String bookingId;
  final RosterPlaceState state;
  final DateTime? checkedInAt;
  final bool replayed;
  final bool pending;
}

/// Where rosters are read and attendance is written: the server, or the Demo.
abstract interface class SessionRosterPort {
  /// The sessions starting in [from] .. [to] (at most 14 days); [mine] only those the caller leads, as teacher
  /// or organiser.
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = true,
  });

  /// The people of [sessionId] and their state.
  Future<SessionRoster> roster(String workspaceId, String sessionId);

  /// Checks [bookingId] in.
  Future<RosterAnswer> checkIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  });

  /// Marks [bookingId] as not come ([came] false) or books a no-show again ([came] true).
  Future<RosterAnswer> markAttendance(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required bool came,
  });

  /// Asks that [bookingId], left as not come by a closed attendance, counts as attended (`session_late_check_in_v1`,
  /// 1178): a request validators decide; the answer is [RosterAnswer.pending].
  Future<RosterAnswer> reportLateCheckIn(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  });

  /// #3635 -- [client], who walks in, booked into [sessionId] and checked in in one step (`session_walk_in_v1`):
  /// a client found, or a new one with a name only. A person already booked is checked in on their own place.
  Future<RosterAnswer> walkIn(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  });
}
