// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time a person of the business is away: asked for and decided, or reported at once. The reason is no part of an
// absence as it is read here. It is read alone, for one absence, by the person and by whoever decides.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;
import 'package:meta/meta.dart';

/// Why a person is away: the one word they choose, never more.
enum AbsenceKind {
  leave('leave'),
  sick('sick'),
  other('other');

  const AbsenceKind(this.wire);

  /// The word as the server keeps it.
  final String wire;
}

/// How much of a day an absence takes: whole days, or one half of a single day.
enum AbsencePart {
  day('day'),
  morning('morning'),
  afternoon('afternoon');

  const AbsencePart(this.wire);

  /// The word as the server takes it.
  final String wire;
}

/// Where an absence stands.
enum AbsenceState {
  requested('requested'),
  approved('approved'),
  declined('declined'),
  withdrawn('withdrawn'),

  /// Reported at once: it holds until the person is back.
  inForce('in_force'),
  ended('ended'),

  /// All that a reader learns who plans, and neither decides nor manages the members.
  away('away'),

  /// A state this build does not know.
  unknown('');

  const AbsenceState(this.wire);

  /// The word as the server writes it.
  final String wire;

  /// The state [wire] names.
  static AbsenceState of(String wire) => values.where((s) => s.wire == wire).firstOrNull ?? unknown;
}

/// One absence as its reader may know it, without the reason.
@immutable
class MemberAbsence {
  const MemberAbsence({
    required this.id,
    required this.memberId,
    required this.state,
    required this.startsAt,
    this.person = '',
    this.practitionerId,
    this.endsAt,
    this.firstDay,
    this.lastDay,
    this.reviewOn,
    this.askedUntil,
    this.eventId,
    this.unanswered = false,
    this.mine = false,
  });

  /// One element of the list, or the answer of a command (which names no person).
  factory MemberAbsence.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'absences_v1');
    return MemberAbsence(
      id: r.string('absence_id'),
      memberId: r.string('member_id'),
      practitionerId: r.textOrAbsent('practitioner_id'),
      person: r.stringOr('person'),
      state: AbsenceState.of(r.string('state')),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTimeOrNull('ends_at'),
      firstDay: r.dateTimeOrNull('first_day'),
      lastDay: r.dateTimeOrNull('last_day'),
      reviewOn: r.dateTimeOrNull('review_on'),
      askedUntil: r.dateTimeOrNull('asked_until'),
      eventId: r.textOrAbsent('event_id'),
      unanswered: r.isTrue('unanswered'),
      mine: r.isTrue('mine'),
    );
  }

  final String id;
  final String memberId;

  /// Who they are to the classes; null for a person who gives none.
  final String? practitionerId;
  final String person;
  final AbsenceState state;
  final DateTime startsAt;

  /// When it ends; null while nobody knows.
  final DateTime? endsAt;

  /// The first and the last day on the business's calendar; null for a reader who learns the interval alone.
  final DateTime? firstDay;
  final DateTime? lastDay;

  /// The day somebody looks again at an absence without an end.
  final DateTime? reviewOn;

  /// The last of the further days asked for, while nobody has answered. The approved end stays what it is.
  final DateTime? askedUntil;

  /// The request a decision is taken on; null for a reader who learns the interval alone.
  final String? eventId;

  /// Declined because the time to answer ran out, not because somebody said no.
  final bool unanswered;
  final bool mine;

  /// Whether the person is not available for this time: approved, reported, or known as away and nothing more.
  bool get takesTime => switch (state) {
    AbsenceState.approved || AbsenceState.inForce || AbsenceState.away => true,
    _ => false,
  };

  /// Whether it is over at [now].
  bool overAt(DateTime now) => state == AbsenceState.ended || (endsAt != null && !endsAt!.isAfter(now));

  /// Whether it stands or waits at [now], so there is still something to know or to do about it.
  bool openAt(DateTime now) => (takesTime || state == AbsenceState.requested) && !overAt(now);

  /// Whether the person may still take it back: asked for, or approved and not begun.
  bool withdrawableAt(DateTime now) =>
      state == AbsenceState.requested || (state == AbsenceState.approved && startsAt.isAfter(now));

  /// Whether the person may say that they are back: it holds and has begun.
  bool returnableAt(DateTime now) =>
      (state == AbsenceState.approved || state == AbsenceState.inForce) && !startsAt.isAfter(now) && !overAt(now);

  /// Whether more days may be asked for: it holds, and no more days wait for an answer.
  bool extendableAt(DateTime now) =>
      (state == AbsenceState.approved || state == AbsenceState.inForce) && !overAt(now) && askedUntil == null;

  /// Whether it touches the time from [from] to [to].
  bool meets(DateTime from, DateTime to) => startsAt.isBefore(to) && (endsAt == null || endsAt!.isAfter(from));

  /// The same absence with another name for the person.
  MemberAbsence named(String person) => MemberAbsence(
    id: id,
    memberId: memberId,
    practitionerId: practitionerId,
    person: person,
    state: state,
    startsAt: startsAt,
    endsAt: endsAt,
    firstDay: firstDay,
    lastDay: lastDay,
    reviewOn: reviewOn,
    askedUntil: askedUntil,
    eventId: eventId,
    unanswered: unanswered,
    mine: mine,
  );
}

/// What a session an absence touches is.
enum TouchedKind {
  lesson('class'),
  course('course'),
  appointment('appointment'),

  /// A kind this build does not know: shown, and changed nowhere from here.
  unknown('');

  const TouchedKind(this.wire);

  /// The word as the server writes it.
  final String wire;
}

/// A person booked into a session an absence touches.
typedef TouchedPlace = ({String bookingId, String memberId, String person});

/// A session, a course date or an appointment led by somebody who is away then.
@immutable
class TouchedSession {
  const TouchedSession({
    required this.sessionId,
    required this.kind,
    required this.service,
    required this.startsAt,
    required this.endsAt,
    required this.practitionerId,
    required this.teaches,
    required this.otherTeacher,
    required this.booked,
    this.people,
  });

  /// One element of the sessions the server lists.
  factory TouchedSession.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'absence_sessions_v1');
    final what = r.string('what');
    return TouchedSession(
      sessionId: r.string('session_id'),
      kind: TouchedKind.values.where((k) => k.wire == what).firstOrNull ?? TouchedKind.unknown,
      service: r.stringOr('service'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
      practitionerId: r.string('practitioner_id'),
      teaches: r.stringOr('role') == 'teacher',
      otherTeacher: r.isTrue('other_teacher'),
      booked: r.integer('booked'),
      people: r.raw('people') == null
          ? null
          : [
              for (final p in r.list('people').map((p) => JsonReader.of(p, context: 'absence_sessions_v1.people')))
                (bookingId: p.string('booking_id'), memberId: p.string('member_id'), person: p.stringOr('person')),
            ],
    );
  }

  final String sessionId;
  final TouchedKind kind;
  final String service;
  final DateTime startsAt;
  final DateTime endsAt;
  final String practitionerId;

  /// Whether the person away teaches it, rather than organises it.
  final bool teaches;

  /// Whether another teacher who is not away remains.
  final bool otherTeacher;
  final int booked;

  /// Who is booked; null for a reader who may not see the people of a class.
  final List<TouchedPlace>? people;

  /// Whether nobody is left to teach it.
  bool get withoutTeacher => teaches && !otherTeacher;

  /// The same session with other people booked.
  TouchedSession withPeople(List<TouchedPlace>? people) => TouchedSession(
    sessionId: sessionId,
    kind: kind,
    service: service,
    startsAt: startsAt,
    endsAt: endsAt,
    practitionerId: practitionerId,
    teaches: teaches,
    otherTeacher: otherTeacher,
    booked: booked,
    people: people,
  );
}

/// The time somebody asks to be away: whole days from [first] to [last], or a [part] of one day.
@immutable
class AbsenceWish {
  const AbsenceWish({
    required this.kind,
    required this.first,
    required this.last,
    this.part = AbsencePart.day,
    this.memberId,
  });

  final AbsenceKind kind;
  final DateTime first;
  final DateTime last;
  final AbsencePart part;

  /// Somebody else, asked for by whoever manages the members; null for oneself.
  final String? memberId;

  /// What tells one wish from another, so the same one sent again keeps its request id.
  String get key => '${memberId ?? ''}|${kind.wire}|${absenceDay(first)}|${absenceDay(last)}|${part.wire}';
}

/// Where absences are asked for, changed and read: the server, or the Demo's memory. Each command answers the first
/// outcome again when its request id is sent again.
abstract interface class MemberAbsencePort {
  /// Asks for the time of [wish].
  Future<MemberAbsence> request(String workspaceId, {required String requestId, required AbsenceWish wish});

  /// Reports that the person is away from now on, with no end; [memberId] names somebody else.
  Future<MemberAbsence> report(
    String workspaceId, {
    required String requestId,
    required AbsenceKind kind,
    String? memberId,
  });

  /// Asks for the days up to [until] as well; for a reported absence, moves the day of the next look there.
  Future<MemberAbsence> extend(
    String workspaceId, {
    required String requestId,
    required String absenceId,
    required DateTime until,
  });

  /// Says that the person is back.
  Future<MemberAbsence> comeBack(String workspaceId, {required String requestId, required String absenceId});

  /// Takes back what was asked for or approved and has not begun.
  Future<MemberAbsence> withdraw(String workspaceId, {required String requestId, required String absenceId});

  /// The absences the reader may know that touch the days from [from] to [to], the last one included.
  Future<List<MemberAbsence>> absences(String workspaceId, {required DateTime from, required DateTime to});

  /// The sessions [absenceId] touches.
  Future<List<TouchedSession>> sessions(String workspaceId, {required String absenceId});

  /// The reason of [absenceId], for the person and for whoever decides; refused to anybody else. Null for a word this
  /// build does not know.
  Future<AbsenceKind?> kind(String workspaceId, {required String absenceId});
}

/// The day as a parameter of the server's functions.
String absenceDay(DateTime day) => isoDay(day);
