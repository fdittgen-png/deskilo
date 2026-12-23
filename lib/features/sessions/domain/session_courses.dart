// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course is one thing to a person: its title, every date still to come, its price, and the place they have in it. What the
// server answers of it (`session_courses_v1`), the answers of booking it whole and of giving it up, and the port that does
// both. The server decides everything: whether a date is full, what is taken off the price, whether the amount stays.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'roster_payment.dart';
import 'session_join_requests.dart' show SessionJoinMode;

/// One date of a course still to come, with the places left on it.
@immutable
class CourseDate {
  const CourseDate({
    required this.sessionId,
    required this.startsAt,
    required this.endsAt,
    required this.placesLeft,
  });

  /// Reads one entry of a course's `sessions`.
  factory CourseDate.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_courses_v1.sessions');
    return CourseDate(
      sessionId: r.string('session_id'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
      placesLeft: r.integer('places_left'),
    );
  }

  final String sessionId;
  final DateTime startsAt;
  final DateTime endsAt;
  final int placesLeft;
}

/// Where a person's place in a course stands.
enum CourseEnrolmentState {
  active('active'),

  /// Given up, by the person or by the business; its amount may still be open.
  cancelled('cancelled'),

  /// A state this app does not know: shown as a place, never acted on.
  other('');

  const CourseEnrolmentState(this.wire);

  /// The state as the server writes it.
  final String wire;

  /// The state [wire] names; [other] for anything else.
  static CourseEnrolmentState of(String? wire) =>
      values.where((s) => s != other && s.wire == wire).firstOrNull ?? other;
}

/// The place a person has in a course, with the amount agreed when they booked it.
@immutable
class CourseEnrolment {
  const CourseEnrolment({
    required this.id,
    required this.state,
    this.priceMinor,
    this.currency,
    this.openMinor,
    this.paidBy,
    this.cancelDeadline,
  });

  /// Reads the `enrolment` of a course.
  factory CourseEnrolment.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_courses_v1.enrolment');
    final paid = r.raw('paid_by');
    return CourseEnrolment(
      id: r.string('id'),
      state: CourseEnrolmentState.of(r.stringOrNull('state')),
      priceMinor: r.intOrNull('price_minor'),
      currency: r.stringOrNull('currency'),
      openMinor: r.intOrNull('open_minor'),
      paidBy: paid == null ? null : PlacePaidBy.fromJson(paid),
      cancelDeadline: r.dateTimeOrNull('cancel_deadline'),
    );
  }

  final String id;
  final CourseEnrolmentState state;

  /// The amount agreed, what was paid for single dates taken off; null for a place that never had an amount.
  final int? priceMinor;
  final String? currency;

  /// What is still owed; null when nothing is.
  final int? openMinor;
  final PlacePaidBy? paidBy;

  /// Until when the course is given up without its amount; null when it has none.
  final DateTime? cancelDeadline;

  /// The person is in the course now.
  bool get active => state == CourseEnrolmentState.active;

  /// Whether giving the course up at [now] is late.
  bool lateAt(DateTime now) =>
      cancelDeadline != null && now.isAfter(cancelDeadline!);
}

/// A course with the dates still to come, as one person may book it.
@immutable
class SessionCourse {
  const SessionCourse({
    required this.id,
    required this.title,
    required this.serviceId,
    required this.occurrences,
    required this.priceMinor,
    required this.currency,
    required this.dates,
    this.vatPercent,
    this.join = SessionJoinMode.direct,
    this.firstFullAt,
    this.deductMinor = 0,
    this.enrolment,
  });

  /// Reads one entry of `session_courses_v1`. An amount without its currency throws, so it is never read as free.
  factory SessionCourse.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_courses_v1');
    final held = r.raw('enrolment');
    return SessionCourse(
      id: r.string('course_series_id'),
      title: r.string('title'),
      serviceId: r.string('service_id'),
      occurrences: r.integer('occurrences'),
      priceMinor: r.integer('price_minor'),
      currency: r.string('currency'),
      vatPercent: r.numOrNull('vat_percent'),
      join:
          SessionJoinMode.of(r.stringOrNull('join_mode')) ??
          SessionJoinMode.direct,
      firstFullAt: r.dateTimeOrNull('first_full_at'),
      deductMinor: r.intOrNull('deduct_minor') ?? 0,
      dates: [for (final d in r.list('sessions')) CourseDate.fromJson(d)],
      enrolment: held == null ? null : CourseEnrolment.fromJson(held),
    );
  }

  /// The id of the course (its series).
  final String id;
  final String title;
  final String serviceId;

  /// How many sessions the whole course has, those already held included.
  final int occurrences;

  /// What the course costs now; 0 for one that costs nothing. This is the amount a booking agrees to.
  final int priceMinor;
  final String currency;

  /// The VAT inside the price; null for a business that charges none.
  final num? vatPercent;

  /// Whether the course is booked or asked for.
  final SessionJoinMode join;

  /// The first date to come without a place for this person; null when every date has one.
  final DateTime? firstFullAt;

  /// What this person paid already for single dates of the course, taken off its price when they book it.
  final int deductMinor;

  /// The dates still to come, the earliest first.
  final List<CourseDate> dates;

  /// The place this person has, or gave up with an amount still open; null when there is none.
  final CourseEnrolment? enrolment;

  /// What booking the course now makes the person owe.
  int get owedMinor => priceMinor > deductMinor ? priceMinor - deductMinor : 0;

  /// Whether [sessionId] is one of the dates still to come.
  bool hasDate(String sessionId) => dates.any((d) => d.sessionId == sessionId);

  /// The person is in this course.
  bool get joined => enrolment?.active ?? false;

  /// Whether the person may book or ask for it now: not in it, with a place on every date to come.
  bool get bookable => !joined && dates.isNotEmpty && firstFullAt == null;
}

/// The answer to a course booked whole.
@immutable
class CourseBooked {
  const CourseBooked({
    required this.enrolmentId,
    required this.sessions,
    required this.currency,
    this.priceMinor,
    this.openMinor,
    this.firstStartsAt,
    this.cancelDeadline,
    this.replayed = false,
  });

  /// Reads the answer of `session_course_book_v1`.
  factory CourseBooked.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_course_book_v1');
    return CourseBooked(
      enrolmentId: r.string('enrolment_id'),
      sessions: r.integer('sessions'),
      priceMinor: r.intOrNull('price_minor'),
      currency: r.stringOr('currency'),
      openMinor: r.intOrNull('open_minor'),
      firstStartsAt: r.dateTimeOrNull('first_starts_at'),
      cancelDeadline: r.dateTimeOrNull('cancel_deadline'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String enrolmentId;

  /// How many dates the person has a place on.
  final int sessions;
  final int? priceMinor;
  final String currency;

  /// What is owed; null when nothing is.
  final int? openMinor;
  final DateTime? firstStartsAt;
  final DateTime? cancelDeadline;

  /// The same request was answered before.
  final bool replayed;
}

/// The answer to a course given up.
@immutable
class CourseCancelled {
  const CourseCancelled({
    required this.enrolmentId,
    required this.state,
    required this.currency,
    this.late = false,
    this.side,
    this.sessions = 0,
    this.openMinor,
    this.creditOpen = false,
    this.replayed = false,
  });

  /// Reads the answer of `session_course_cancel_v1`.
  factory CourseCancelled.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_course_cancel_v1');
    return CourseCancelled(
      enrolmentId: r.string('enrolment_id'),
      state: CourseEnrolmentState.of(r.stringOrNull('state')),
      late: r.isTrue('late'),
      side: r.stringOrNull('side'),
      sessions: r.intOrNull('sessions') ?? 0,
      openMinor: r.intOrNull('open_minor'),
      currency: r.stringOr('currency'),
      creditOpen: r.isTrue('credit_open'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String enrolmentId;
  final CourseEnrolmentState state;

  /// Given up by the person after the deadline.
  final bool late;

  /// Who gave it up: `person` or `business`.
  final String? side;

  /// How many places were freed.
  final int sessions;

  /// What stays owed; null when nothing does.
  final int? openMinor;
  final String currency;

  /// An invoice was paid that the business still has to give back.
  final bool creditOpen;

  /// The same request was answered before.
  final bool replayed;
}

/// Where courses are read, booked whole and given up: the server, or the Demo.
abstract interface class SessionCoursePort {
  /// The courses of [workspaceId] with dates to come, and those [memberId] (null: the caller) is in or still owes.
  Future<List<SessionCourse>> courses(String workspaceId, {String? memberId});

  /// Books every date to come of [courseSeriesId] for [memberId] at [agreedMinor], the price the person saw.
  Future<CourseBooked> book(
    String workspaceId, {
    required String requestId,
    required String courseSeriesId,
    required String memberId,
    required int agreedMinor,
  });

  /// Gives up [enrolmentId]: every place still to come.
  Future<CourseCancelled> cancel(
    String workspaceId, {
    required String requestId,
    required String enrolmentId,
  });
}
