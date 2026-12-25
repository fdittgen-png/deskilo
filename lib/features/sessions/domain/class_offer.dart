// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class to come as one person sees it: its places, who gives it, what it costs them and what they hold in it. The server
// decides every rule; here is only what the person is shown and offered.
import 'package:meta/meta.dart';

import 'class_feed.dart';
import 'class_filter.dart';
import 'class_price.dart';
import 'session_booking.dart';
import 'session_courses.dart';
import 'session_join_requests.dart';

@immutable
class ClassOffer {
  const ClassOffer(
    this.session, {
    this.mine,
    this.course,
    this.leaders = const [],
    this.teachers = const [],
    this.business,
    this.price,
    this.unpaid = false,
    this.onRequest = false,
    this.request,
  });

  /// A class of the directory in Me: it names its business and no room, and a priced one is paid with a pass.
  ClassOffer.listed(ClassListing row)
    : this(
        BookableSession(
          id: row.id,
          serviceName: row.service,
          startsAt: row.start,
          endsAt: row.end,
          capacity: row.capacity,
          taken: row.capacity - row.left,
          practitionerId: row.practitioner ?? '',
          serviceId: row.serviceId ?? '',
          level: row.level ?? '',
        ),
        mine: switch (row.booking) {
          final booking? => MySessionBooking(
            id: booking,
            sessionId: row.id,
            state: row.state,
            cancelDeadline: row.deadline,
          ),
          null => null,
        },
        leaders: row.leaderNames,
        teachers: row.teachers,
        business: (id: row.workspace, name: row.name ?? ''),
        price: switch (row.currency) {
          final currency? when row.price > 0 => ClassPrice(
            sessionId: row.id,
            priceMinor: row.price,
            currency: currency,
          ),
          _ => null,
        },
        unpaid: row.state == SessionBookingState.held,
      );

  final BookableSession session;

  /// What the person holds in it, never a booking they cancelled.
  final MySessionBooking? mine;

  /// The course it is a session of, once the courses are read; null for a class of its own.
  final SessionCourse? course;

  /// The names of who leads it, the lead first, as far as this person may see them; empty when nobody is named.
  final List<String> leaders;

  /// Those of them who teach it: it is found under each.
  final List<({String id, String name})> teachers;

  /// Whether everybody named teaches it: only then does the word for a teacher fit the names. An organiser among them, or
  /// named alone because the teacher did not agree to be, makes it false.
  bool get onlyTeachersNamed => leaders.length == teachers.length;

  /// The business that gives it, where the classes of several stand together.
  final ({String id, String name})? business;

  /// What it costs; null when it is free or its price is not read.
  final ClassPrice? price;

  /// Whether the place they hold still waits for the pass bought for it to be paid.
  final bool unpaid;

  /// Whether it is asked for instead of booked, and the person's latest request for it.
  final bool onRequest;
  final JoinRequest? request;

  /// What the dates of one class have in common.
  String get classKey => session.serviceId.isEmpty ? session.serviceName : session.serviceId;

  bool get booked => mine?.state.confirmed ?? false;

  /// Whether the person's place may go to another date of the class: a course is booked whole, and an appointment has a
  /// way of its own.
  bool movableAt(DateTime now) =>
      mine?.state == SessionBookingState.booked &&
      !mine!.lateAt(now) &&
      !session.appointment &&
      session.courseSeriesId == null &&
      session.startsAt.isAfter(now);

  /// Whether a place in another date of the class may come here: into a class that is booked by itself, at once.
  bool get takesMoved => mine == null && !onRequest && session.courseSeriesId == null && session.placesLeft > 0;

  bool keptBy(ClassFilter filter) =>
      filter.keeps(service: classKey, practitioners: teachers.map((teacher) => teacher.id), level: session.level);

  /// The other dates of the class among [offers] that start after [now], by date.
  List<ClassOffer> otherDates(Iterable<ClassOffer> offers, DateTime now) => [
    for (final offer in offers)
      if (offer.classKey == classKey &&
          offer.session.id != session.id &&
          !offer.session.appointment &&
          offer.session.startsAt.isAfter(now))
        offer,
  ]..sort((a, b) => a.session.startsAt.compareTo(b.session.startsAt));
}
