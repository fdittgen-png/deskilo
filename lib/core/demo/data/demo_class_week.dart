// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes of one Demo business, from one timetable: the planner, the classes people book, the rosters and Me read the
// sessions this walk makes, so they name the same ones by the same id, time, room, teacher, leaders and places. A closed
// day has none, a date cancelled or moved is so for all of them, and a class added to the timetable can be booked.
import 'package:timezone/timezone.dart' as tz;

import '../../../features/sessions/domain/appointment_terms.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../demo_clock.dart' show demoDateOf;
import '../demo_space_ids.dart';
import '../seed/demo_class_bookings.dart';
import '../seed/demo_course_features.dart';
import '../seed/demo_session_seed.dart';
import '../seed/demo_studio_given_by.dart' show demoStudioTeacherOf;
import '../seed/demo_studio_history_money.dart' show demoStudioHistoryOf;
import '../seed/demo_studio_history_seed.dart' show DemoStudioHistory;
import 'demo_money.dart';
import 'demo_sessions.dart' show DemoSessionBooking;

/// The timetable of a Demo business, which tells [changed] once one of its dates changed; what an entry changed is read by
/// the next walk.
class DemoClassTimetable extends InMemorySessionTimetable {
  DemoClassTimetable({
    required super.today,
    required super.location,
    required super.entries,
    required super.booked,
    required super.dates,
  });

  /// Told after a date changed, so that whoever booked it is told at once.
  Future<void> Function()? changed;

  @override
  Future<int> saveDate(
    String workspaceId,
    String entryId, {
    required int expectedRevision,
    required DateTime recurrenceDate,
    required DateChange? change,
  }) async {
    final revision = await super.saveDate(
      workspaceId,
      entryId,
      expectedRevision: expectedRevision,
      recurrenceDate: recurrenceDate,
      change: change,
    );
    await changed?.call();
    return revision;
  }
}

/// The planner's week, which says how many people have a place in each class.
class DemoCountedPlan extends TimetableSessionPlan {
  DemoCountedPlan({
    required super.timetable,
    required super.location,
    required super.serviceName,
    required super.dateChanges,
    required super.bookedDates,
    required super.standing,
    required this.placesTaken,
    required this.givenBy,
    required this.appointments,
  });

  /// The appointments people have, each as a session of one: the planner shows them beside the classes, in the time of
  /// whoever gives them.
  final Iterable<PlannedSession> Function() appointments;

  /// Who gave the session of an id; null for one that is still to come, which the timetable knows.
  final String? Function(String sessionId) givenBy;

  /// How many places of the session of an id are taken; null for one nobody keeps a count of.
  final int? Function(String sessionId) placesTaken;

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async => [
    for (final s in await super.sessions(workspaceId, from: from, to: to))
      if ((placesTaken(s.id), givenBy(s.id)) case (final taken, final teacher)
          when teacher != null || (s.booked > 0 && (taken ?? 0) > 0))
        PlannedSession(
          id: s.id, serviceId: s.serviceId, serviceName: s.serviceName,
          practitionerId: teacher ?? s.practitionerId, startsAt: s.startsAt, endsAt: s.endsAt, capacity: s.capacity,
          roomId: s.roomId, state: s.state,
          revision: s.revision, entryId: s.entryId, recurrenceDate: s.recurrenceDate,
          booked: s.booked > 0 && (taken ?? 0) > 0 ? taken! : s.booked, leaders: teacher == null ? s.leaders : const [],
        )
      else
        s,
    for (final a in appointments())
      if (!a.startsAt.isBefore(from) && a.startsAt.isBefore(to)) a,
  ];
}

/// The weeks of classes of the business [workspaceId] whose money is [money].
class DemoClassWeek {
  DemoClassWeek(this.money, this.workspaceId, {DateTime Function()? clock}) : clock = clock ?? money.clock;

  final DemoMoney money;
  final String workspaceId;

  /// The Demo's clock.
  final DateTime Function() clock;

  /// The business's time zone as its settings say; null keeps the one it starts with.
  String? Function()? zoneName;

  /// The days the business is closed, as they are now.
  Iterable<DateTime> Function()? closedDays;

  /// The rooms as they were changed since; null reads the ones the Demo starts with.
  Future<List<SessionRoom>> Function()? roomsNow;

  /// The rooms as their own page left them, which stays when nobody looks at the classes any more.
  Future<List<SessionRoom>> Function()? roomsKept;

  /// The class rooms as they are now, the retired ones among them.
  Future<List<SessionRoom>> rooms() async =>
      await (roomsNow ?? roomsKept)?.call() ?? demoSessionRooms[workspaceId] ?? const [];

  tz.Location get zone => workspaceLocationOf(
    zoneName?.call() ?? (workspaceId == demoStudioSpaceId ? demoStudioZone : demoReferenceZone),
  );

  DateTime get _today => demoDateOf(clock());

  /// The timetable, one for whoever looks at the business.
  late final DemoClassTimetable timetable = DemoClassTimetable(
    today: clock,
    location: () => zone,
    entries: demoSessionTimetable(_today, now: clock()),
    booked: demoSessionBooked(_today),
    dates: demoSessionDateChanges(_today),
  )..now = clock;

  Future<String> _serviceName(String ws, String id) async =>
      (await money.commercialTerms.fetchServices(ws, includeInactive: true))
          .where((s) => s.id == id)
          .firstOrNull
          ?.name ??
      '';

  /// The planner's week. The name of a service is read before the dates are drawn, so the book has followed the timetable
  /// by then, and a session booked on the classes page is booked here.
  late final SessionPlanReader plan = DemoCountedPlan(
    timetable: timetable,
    location: () => zone,
    serviceName: (ws, id) async {
      await book.refresh();
      return _serviceName(ws, id);
    },
    dateChanges: _changesOf,
    bookedDates: (id) => {...?timetable.booked[id]},
    standing: timetable.standingOf,
    placesTaken: (id) => book.sessionOf(id)?.taken,
    givenBy: _gaveIt,
    appointments: () => [
      for (final s in book.offered)
        if (s.appointment && s.taken > 0)
          PlannedSession(
            id: s.id, serviceId: s.serviceId, serviceName: s.serviceName, practitionerId: s.practitionerId,
            startsAt: s.startsAt, endsAt: s.endsAt, capacity: s.capacity, booked: s.taken,
            roomId: demoSessionRooms[workspaceId]?.where((r) => r.name == s.roomName).firstOrNull?.id,
          ),
    ],
  );

  /// The same walk with the dates called off, for the bookings they had.
  late final _withCancelled = TimetableSessionPlan(
    timetable: timetable,
    location: () => zone,
    serviceName: _serviceName,
    dateChanges: (id) => _changesOf(id, calledOff: false),
    standing: timetable.standingOf,
  );

  /// The classes as they are given, read without their bookings: for whoever asks only what takes a room.
  late final SessionPlanReader given = TimetableSessionPlan(
    timetable: timetable,
    location: () => zone,
    serviceName: _serviceName,
    dateChanges: _changesOf,
    standing: timetable.standingOf,
  );

  /// The entries of the timetable that go on, each with the name of its service.
  Future<List<({TimetableEntry entry, String title})>> weekly() async => [
    for (final entry in await timetable.entries(workspaceId))
      if (!entry.retired) (entry: entry, title: await _serviceName(workspaceId, entry.serviceId)),
  ];

  /// The dates from [from] to [until] on which the class of [entry] is given in its own room.
  Iterable<DateTime> datesInRoom(TimetableEntry entry, {required DateTime from, required DateTime until}) {
    final changes = timetable.dateChangesOf(entry.id);
    return occurrencesOf(
      entry.draft,
      location: zone,
      from: from,
      until: until,
      closed: _closed,
      courseSize: entry.course?.occurrences,
    ).map((o) => o.recurrenceDate).where((day) => switch (changes[day]) {
      DateCancelled() => false,
      DateMoved(:final roomId) || DateRestaffed(:final roomId) => roomId == null || roomId == entry.roomId,
      _ => true,
    });
  }

  /// The days the business is closed, as the timetable names a date.
  Set<DateTime> get _closed => {
    for (final d in closedDays?.call() ?? const <DateTime>[]) DateTime(d.year, d.month, d.day),
  };

  /// What becomes of the dates of the entry [id]: as the timetable has it, and none on a closed day. The dates the business
  /// called off are left as they were unless [calledOff].
  Map<DateTime, DateChange> _changesOf(String id, {bool calledOff = true}) {
    final closed = _closed;
    return {
      for (final d in closed) d: const DateCancelled(),
      for (final MapEntry(:key, :value) in timetable.dateChangesOf(id).entries)
        if (closed.contains(value is DateMoved ? value.date : key))
          key: const DateCancelled()
        else if (calledOff || value is! DateCancelled)
          key: value,
    };
  }

  /// From a week ago to [weeks] weeks from now: the classes the Demo holds.
  ({DateTime from, DateTime to}) _span(int weeks) {
    final now = clock();
    return (
      from: now.subtract(const Duration(days: DateTime.daysPerWeek)),
      to: now.add(Duration(days: weeks * DateTime.daysPerWeek)),
    );
  }

  /// The classes people book, from last week to as far ahead as the business plans, each said to be called off or not; a
  /// course is booked whole and is not among them.
  Future<List<({BookableSession session, bool off})>> classes() async {
    final rooms = await roomsNow?.call() ?? demoSessionRooms[workspaceId] ?? const <SessionRoom>[];
    final courses = {for (final e in await timetable.entries(workspaceId)) if (e.course != null) e.id};
    final (:from, :to) = _span(await timetable.weeksAhead(workspaceId));
    return [
      for (final s in await _withCancelled.sessions(
        workspaceId,
        from: from,
        to: to,
      ))
        if (!courses.contains(s.entryId))
          (
            session: BookableSession(
              id: s.id, serviceId: s.serviceId, serviceName: s.serviceName, startsAt: s.startsAt, endsAt: s.endsAt,
              capacity: s.capacity, practitionerId: _givenBy(s.id, s.practitionerId, s.leaders).teacher,
              leaders: _givenBy(s.id, s.practitionerId, s.leaders).leaders,
              level: demoClassLevels[s.serviceId] ?? '', join: _joined(s.serviceId),
              roomName: rooms.where((r) => r.id == s.roomId).firstOrNull?.name ?? '',
            ),
            off: timetable.dateChangesOf(s.entryId!)[s.recurrenceDate] is DateCancelled,
          ),
    ];
  }

  /// The classes the Demo starts with, for a reader who cannot wait for the first walk: the same as that walk finds, a date
  /// moved to another day among them.
  List<({BookableSession session, bool off})> starting() {
    final today = _today, closed = _closed, changes = demoSessionDateChanges(today);
    final (:from, :to) = _span(timetable.productWeeksAhead);
    // when the date of [change] begins: where it was moved to, else as the timetable has it
    DateTime at(DateChange? change, DateTime planned) => switch (change) {
      DateMoved(:final date, :final startMinute) =>
        tz.TZDateTime(zone, date.year, date.month, date.day, 0, startMinute),
      _ => planned,
    };
    return [
      for (final e in demoSessionTimetable(today, now: clock())[workspaceId] ?? const <TimetableEntry>[])
        if (e.course == null)
          for (final o in occurrencesOf(
            e.draft,
            location: zone,
            from: DateTime(today.year, today.month, today.day - DateTime.daysPerWeek),
            // a week past the end, which the times below cut
            until: to.add(const Duration(days: DateTime.daysPerWeek)),
          ))
            if (changes[e.id]?[o.recurrenceDate] case final change
                when !closed.contains(change is DateMoved ? change.date : o.recurrenceDate))
              if (at(change, o.startsAt) case final startsAt when !startsAt.isBefore(from) && startsAt.isBefore(to))
              if (_givenBy(demoSessionIdOf(e.id, o.recurrenceDate), e.practitionerId, e.leaders) case final by)
              (
                session: BookableSession(
                  id: demoSessionIdOf(e.id, o.recurrenceDate), serviceId: e.serviceId,
                  serviceName: money.services.where((s) => s.id == e.serviceId).firstOrNull?.name ?? '',
                  startsAt: startsAt.toUtc(), endsAt: startsAt.add(Duration(minutes: e.durationMinutes)).toUtc(),
                  capacity: e.capacity, practitionerId: by.teacher, leaders: by.leaders,
                  level: demoClassLevels[e.serviceId] ?? '', join: _joined(e.serviceId),
                  roomName: demoSessionRooms[workspaceId]?.where((r) => r.id == e.roomId).firstOrNull?.name ?? '',
                ),
                off: change is DateCancelled,
              ),
    ];
  }

  /// The years behind the business; null where it has none.
  DemoStudioHistory? get history => demoStudioHistoryOf(money);

  /// The ids of the classes of those years, once they are known.
  Set<String>? _held;

  /// Who gives the class [id] that the timetable has with [practitionerId] and [leaders]: one of the years behind the
  /// business has whoever stood there that day, alone.
  ({String teacher, List<SessionLeader> leaders}) _givenBy(
    String id,
    String practitionerId,
    List<SessionLeader> leaders,
  ) => switch (_gaveIt(id)) {
    final teacher? => (teacher: teacher, leaders: const []),
    null => (teacher: practitionerId, leaders: _several(leaders)),
  };

  /// Who gave the class [id] of the years behind the business, the stand-in where there was one: every page and every
  /// figure asks here. Null for any other class, which the timetable knows.
  String? _gaveIt(String id) {
    final years = history;
    if (years == null) return null;
    final held = _held ??= {for (final c in years.classes) c.id};
    return held.contains(id) ? demoStudioTeacherOf(years, id) : null;
  }

  /// The classes the business gave in the years behind it, in their order, with the places that were taken to the end. The
  /// last of them are on the timetable's walk too, under the same ids.
  List<BookableSession> past() {
    final years = history;
    if (years == null) return const [];
    final entries = {
      for (final e in demoSessionTimetable(_today)[workspaceId] ?? const <TimetableEntry>[]) e.id: e,
    };
    final names = {for (final s in money.services) s.id: s.name};
    final rooms = {for (final r in demoSessionRooms[workspaceId] ?? const <SessionRoom>[]) r.id: r.name};
    final taken = <String, int>{};
    for (final b in years.bookings) {
      if (!b.outcome.isCancelled) taken[b.held.id] = (taken[b.held.id] ?? 0) + 1;
    }
    return [
      for (final c in years.classes)
        if (entries[c.entryId] case final e?)
          if (tz.TZDateTime(zone, c.day.year, c.day.month, c.day.day, 0, c.startMinute) case final at)
            BookableSession(
              id: c.id, serviceId: c.serviceId, serviceName: names[c.serviceId] ?? '', startsAt: at.toUtc(),
              endsAt: at.add(Duration(minutes: c.minutes)).toUtc(), capacity: c.places,
              practitionerId: demoStudioTeacherOf(years, c.id),
              level: demoClassLevels[c.serviceId] ?? '', roomName: rooms[e.roomId] ?? '',
            ).withPlaces(taken: taken[c.id] ?? 0, waiting: 0, priced: true),
    ];
  }

  /// How a class of [serviceId] is joined: the one on request by asking, any other by booking.
  static SessionJoinMode? _joined(String serviceId) =>
      serviceId == demoInversionsServiceId ? SessionJoinMode.request : null;

  /// The leaders the classes page names: [all] when they are several.
  static List<SessionLeader> _several(List<SessionLeader> all) => all.length > 1 ? all : const [];

  /// The book of its classes, made when it is first read.
  late final DemoSessionBooking book = DemoSessionBooking.of(this);
}

final _weeks = Expando<DemoClassWeek>('demo classes');

/// The classes of the business whose money is [money]; a money no business was named for is Studio Brighton's when its
/// catalogue has the studio's course, else the reference business's.
DemoClassWeek demoClassesOf(DemoMoney money) => _weeks[money] ??= DemoClassWeek(
  money,
  money.services.any((s) => s.id == demoBrightonCourse.id) ? demoStudioSpaceId : demoFirstSpaceId,
);

/// Says that [money] is that of the business [workspaceId], on the clock [zoneName] names and closed on [closedDays].
void demoClassesAt(
  DemoMoney money,
  String workspaceId, {
  required String? Function() zoneName,
  required Iterable<DateTime> Function() closedDays,
}) {
  final known = _weeks[money];
  if (known == null || known.workspaceId != workspaceId) _weeks[money] = DemoClassWeek(money, workspaceId);
  _weeks[money]!
    ..zoneName ??= zoneName
    ..closedDays ??= closedDays;
}

/// The rosters of the classes in [book], beside those of its [courses]: who has a place there is who the book says, and
/// what the desk marks is kept.
class DemoClassRosters implements RosterCourses {
  DemoClassRosters(
    this.book,
    this.courses, {
    required this.currency,
    required this.nameOf,
    required this.practitioners,
  });

  final DemoSessionBooking book;
  final RosterCourses courses;
  final String currency;

  /// The name the business knows a member by.
  final String Function(String memberId) nameOf;

  /// Who gives the classes, for their names.
  final List<SessionPractitioner> practitioners;

  @override
  Iterable<SessionRoster> get rosters => [
    for (final s in book.offered)
      if (courses.rosterOf(s.id) == null) _of(s),
    ...courses.rosters,
  ];

  @override
  SessionRoster? rosterOf(String sessionId) {
    final course = courses.rosterOf(sessionId);
    if (course != null) return course;
    final s = book.sessionOf(sessionId);
    return s == null || !book.isOffered(sessionId) ? null : _of(s);
  }

  /// The rosters of the classes that are over, each with the places it was made from: years of them are read at once, and
  /// one is made again only when the desk corrected it.
  final _over = <String, ({List<RosterPlace> places, SessionRoster roster})>{};

  /// The roster of [s]; one that is over is kept.
  SessionRoster _of(BookableSession s) {
    final kept = s.endsAt.isAfter(book.now()) ? null : book.keptPlacesOf(s.id);
    if (kept == null) return _made(s);
    final known = _over[s.id];
    if (known != null && identical(known.places, kept)) return known.roster;
    final roster = _made(s);
    _over[s.id] = (places: kept, roster: roster);
    return roster;
  }

  /// The roster of [s] as the book has its places now.
  SessionRoster _made(BookableSession s) {
    final names = {for (final p in practitioners) p.id: p.displayName};
    final leaders = s.leaders.isEmpty ? [SessionLeader(s.practitionerId)] : s.leaders;
    final now = book.now();
    return SessionRoster(
      sessionId: s.id, startsAt: s.startsAt, endsAt: s.endsAt, service: s.serviceName, room: s.roomName,
      state: s.endsAt.isAfter(now) ? RosterSessionState.scheduled : RosterSessionState.completed,
      practitioner: names[s.practitionerId] ?? '',
      capacity: s.capacity,
      places: book.placesOf(s, currency: currency, nameOf: nameOf),
      courseOwed: book.lateOwedOf(s, currency: currency, nameOf: nameOf),
      leaders: [
        for (final l in leaders) SessionLeader(l.practitionerId, role: l.role, name: names[l.practitionerId] ?? ''),
      ],
    );
  }

  @override
  void keep(SessionRoster roster) =>
      courses.rosterOf(roster.sessionId) == null ? book.keepPlaces(roster) : courses.keep(roster);

  @override
  Iterable<({SessionRoster session, PlacePayment payment})> get open => courses.open;

  @override
  bool holds(String bookingId) => courses.holds(bookingId);

  @override
  void dropped(String bookingId) => courses.dropped(bookingId);

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) => courses.settle(workspaceId, requestId: requestId, bookingId: bookingId, how: how);
}

/// What a place costs in each class of the book, by the prices of the services, and what the people hold.
class DemoPlacePayments extends InMemoryPlacePayments {
  /// With [held] the passes are the ones the desk's store keeps, else those of today's rosters.
  DemoPlacePayments(this.book, {required super.currency, required super.prices, super.held})
    : super(passes: demoRosterPasses);

  final DemoSessionBooking book;

  /// The service of a session: the prices are kept by it.
  String _serviceOf(String sessionId) => book.sessionOf(sessionId)?.serviceId ?? '';

  @override
  int priceOf(String sessionId) => super.priceOf(_serviceOf(sessionId));
}

/// The Demo's day of rosters, over the classes as they are when it is read.
class DemoSessionRoster extends InMemorySessionRoster {
  DemoSessionRoster(
    this.book, {
    required super.sessions,
    required super.now,
    super.mine = const {},
    super.badgeHolder,
    super.payments,
    super.tellsMoney,
    this.nameOf = _noName,
  });

  final DemoSessionBooking book;

  /// The name of a member who waits.
  final String Function(String memberId) nameOf;

  static String _noName(String memberId) => '';

  /// Every class with its places, for a reader who cannot wait: before the first walk, the ones the Demo starts with.
  @override
  Iterable<SessionRoster> get sessions {
    if (!book.isWalked) book.startNow();
    return super.sessions;
  }

  /// The reader's own class, or an appointment they give: that has no roster, and they ask for a substitute all the same.
  @override
  SessionRoster? ownSession(String sessionId) => super.ownSession(sessionId) ?? switch (book.sessionOf(sessionId)) {
    final s? when s.appointment && s.practitionerId == practitionerId && book.isOffered(sessionId) => SessionRoster(
        sessionId: s.id, startsAt: s.startsAt, endsAt: s.endsAt, state: RosterSessionState.scheduled,
        service: s.serviceName, practitioner: '', room: s.roomName, capacity: s.capacity, places: const []),
    _ => null,
  };

  @override
  Future<List<RosterDaySession>> day(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    bool mine = true,
  }) async {
    await book.refresh();
    return super.day(workspaceId, from: from, to: to, mine: mine);
  }

  @override
  Future<SessionRoster> roster(String workspaceId, String sessionId) async {
    await book.refresh();
    final roster = await super.roster(workspaceId, sessionId);
    return roster.withPlaces(roster.places, waiting: book.waitingOn(sessionId, nameOf: nameOf));
  }
}

/// The person's bookings in every Demo business that holds classes, each in its own book.
class DemoMyBookings implements SessionBookingPort, CancelTermsPort {
  const DemoMyBookings(this.bookOf);

  final DemoSessionBooking Function(String workspaceId) bookOf;

  @override
  Future<CancelTerms> cancelTerms(String workspaceId, {required String bookingId}) =>
      bookOf(workspaceId).cancelTerms(workspaceId, bookingId: bookingId);

  @override
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to}) =>
      bookOf(workspaceId).upcoming(workspaceId, from: from, to: to);

  @override
  Future<Map<String, SessionTeacher>> teachers(String workspaceId) => bookOf(workspaceId).teachers(workspaceId);

  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) =>
      bookOf(workspaceId).bookingsOf(workspaceId, memberId);

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) => bookOf(workspaceId).book(workspaceId, requestId: requestId, sessionId: sessionId, memberId: memberId);

  @override
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId}) =>
      bookOf(workspaceId).cancel(workspaceId, requestId: requestId, bookingId: bookingId);

  @override
  Future<SessionBookingAnswer> move(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  }) => bookOf(workspaceId).move(workspaceId, requestId: requestId, bookingId: bookingId, sessionId: sessionId);

  @override
  Future<SessionBookingAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) =>
      bookOf(workspaceId).checkIn(workspaceId, requestId: requestId, bookingId: bookingId);
}
