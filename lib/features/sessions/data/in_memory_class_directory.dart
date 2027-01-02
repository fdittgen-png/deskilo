// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4993 -- the class directory answered in memory (the Demo's): a business's classes of the next two weeks from its
// booking port, the audience a manager chose for each, the business's switch and its teacher's opt-in, kept per book.
import '../../../core/ids/request_id.dart';
import '../../profile/domain/personal_info.dart';
import '../domain/session_booking.dart';
import '../domain/session_leaders.dart';
import 'class_directory.dart';

final _audiences = Expando<Map<String, String>>('class audiences');

/// How far ahead the directory in memory lists classes.
const Duration _classHorizon = Duration(days: 15);

/// One page of the directory and one more, so the page knows a next one exists.
const _pageAndOne = 51;

/// The directory over [book], as the business [ws] (a manager) or as the member [member] sees it.
class InMemoryClassDirectory implements ClassDirectory {
  InMemoryClassDirectory(
    this.book,
    this.now,
    this.ws,
    this.name,
    this.member, {
    required this.manager,
    this.zoneOf,
    this.audience = ClassAudience.off,
    this.leadersOf,
  });
  final SessionBookingPort book;
  final DateTime Function() now;
  final String ws;
  final String Function(String) name;
  final String Function() member;
  final bool manager;

  /// #3634 -- the business's time zone, said in the booking confirmation; null names none.
  final String? Function(String)? zoneOf;

  /// #3634 -- the audience of a class no manager chose one for (the Demo's studio shows its classes to its members).
  final ClassAudience audience;

  /// Who leads the session of an id, in their order; null or an empty answer leaves its practitioner alone.
  final List<SessionLeader> Function(String sessionId)? leadersOf;

  /// The leaders of [sessionId] by their names among [people]: everybody for the business, else only who agreed.
  List<SessionLeader> _named(String sessionId, Map<String, SessionTeacher> people) => [
    for (final l in leadersOf?.call(sessionId) ?? const <SessionLeader>[])
      if (people[l.practitionerId] case SessionTeacher(:final name, :final agreed) when manager || agreed)
        SessionLeader(l.practitionerId, role: l.role, name: name),
  ];

  Map<String, String> get choices => _audiences[book] ??= {};
  bool get enabled => choices['$ws/workspace'] == 'on';
  bool get teacher => choices['$ws/teacher'] == 'on';

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async {
    final bookings = await book.bookingsOf(ws, member());
    final from = now();
    final classes = await book.upcoming(ws, from: from, to: from.add(_classHorizon));
    final teachers = await book.teachers(ws);
    final rows = <ClassListing>[];
    for (final s in classes) {
      final mine = bookings.where((b) => b.sessionId == s.id && b.state != SessionBookingState.cancelled).firstOrNull;
      if (booking != null && mine?.id != booking) continue;
      final audience = ClassAudience.of(choices['$ws/${s.id}'] ?? this.audience.wire);
      // the directory is read by everybody: only a teacher who agreed is named
      final named = switch (teachers[s.practitionerId]) {
        SessionTeacher(:final name, agreed: true) => name,
        _ => null,
      };
      if (!manager && audience == ClassAudience.off && mine == null) continue;
      rows.add(ClassListing(
        id: s.id, workspace: ws, name: name(ws), service: s.serviceName, start: s.startsAt, end: s.endsAt,
        capacity: s.capacity, left: s.placesLeft, public: enabled && teacher, audience: audience,
        booking: mine?.id, state: mine?.state ?? SessionBookingState.unknown, deadline: mine?.cancelDeadline,
        serviceId: s.serviceId.isEmpty ? null : s.serviceId, level: s.level.isEmpty ? null : s.level,
        teacher: named, practitioner: named == null ? null : s.practitionerId, timeZone: zoneOf?.call(ws),
        leaders: _named(s.id, teachers),
      ));
    }
    return ClassFeed(
      configure: manager,
      enabled: enabled,
      items: rows.skip(offset).take(_pageAndOne).toList(),
      teachers: [
        if (!manager && booking == null) ClassTeacherOptIn(id: 'teacher', workspace: ws, name: name(ws), enabled: teacher),
      ],
    );
  }

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {
    choices['$workspace/${id ?? kind}'] = value;
  }

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async {
    if (cancel == null) {
      await book.book(workspace, requestId: newRequestId(), sessionId: id, memberId: member());
    } else {
      await book.cancel(workspace, requestId: newRequestId(), bookingId: cancel);
    }
  }

  /// The Demo sells no pass: what its person holds pays for its classes, so the offer says so and books directly.
  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async =>
      ClassBuyOffer(seller: name(workspace), cancelHours: 0, holdMinutes: 0, covered: true);

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
      {required String requestId, PersonalInfo? buyer, bool monthly = false}) async {
    final booked = await book.book(workspace, requestId: requestId, sessionId: session, memberId: member());
    return ClassBuyOutcome(booking: booked.state);
  }

  /// No place is ever held for a purchase in the Demo, so there is none to release.
  @override
  Future<ClassPurchase> release(String workspace, String purchase) =>
      throw StateError('the Demo holds no purchased place');
}
