// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's courses, as the server keeps them, over the same book the classes are booked in: a course is booked whole or
// not at all, at the price the person saw, with a place on every date to come; it is owed once and settled by one invoice;
// one evening given up changes no amount, the last one gives the course up. Given up in time it costs nothing (an invoice is
// credited), late or once it began it stays owed. The dates of a course come from its entry on the timetable, so one put on
// the timetable in the Demo is booked like the one it starts with.
//
// Not modelled, because the Demo has none: a place of a course held for an online payment, one offered from a waiting
// list, and a single place paid before the course (nothing is taken off the price).
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show creditableLines;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import '../seed/demo_course_features.dart';
import '../seed/demo_pass_invoice.dart' show issueDemoInvoiceLine;
import '../seed/demo_session_facts.dart' show demoSessionCancelHours;
import '../seed/demo_session_seed.dart'
    show demoSessionPractitioners, demoSessionRooms;
import 'demo_money.dart';
import 'demo_sessions.dart' show DemoSessionBooking, demoSessionRefusal;

/// A person's place in a course: the amount they agreed to, their booking on each date, and what became of it.
class _Enrolment {
  _Enrolment({
    required this.id,
    required this.seriesId,
    required this.memberId,
    required this.person,
    required this.priceMinor,
    required this.firstStartsAt,
  });

  final String id;
  final String seriesId;

  /// Who has the place: another record from the day the two of one person are joined.
  String memberId;
  String person;
  final int priceMinor;
  final DateTime firstStartsAt;

  /// The booking of each session of the course, given up ones included.
  final Map<String, String> bookings = {};
  bool active = true;
  bool late = false;
  String? side;

  /// Given up, and owed all the same.
  bool priceKept = false;
  PlacePaidBy? paidBy;
  String? invoiceId;

  /// Until when it is given up without its amount.
  DateTime get cancelDeadline =>
      firstStartsAt.subtract(const Duration(hours: demoSessionCancelHours));

  /// What is still owed; null when nothing is.
  int? get openMinor =>
      priceMinor > 0 && (active || priceKept) && paidBy == null
      ? priceMinor
      : null;
}

/// [places] with the one of [bookingId] held by [memberId], named [person]; the others as they are.
List<RosterPlace> demoPlacesHeldBy(
  List<RosterPlace> places,
  String bookingId, {
  required String memberId,
  required String person,
}) => [
  for (final p in places)
    if (p.bookingId == bookingId)
      RosterPlace(
        bookingId: p.bookingId,
        memberId: memberId,
        person: person,
        state: p.state,
        checkedInAt: p.checkedInAt,
        checkedInVia: p.checkedInVia,
        payment: p.payment,
      )
    else
      p,
];

/// The courses of one Demo business, whose money is [_money] and whose bookings are in [_book].
class DemoSessionCourses implements SessionCoursePort, RosterCourses {
  DemoSessionCourses(this._money, this._book);

  final DemoMoney _money;
  final DemoSessionBooking _book;

  /// The member who asks; '' for nobody.
  String Function()? me;

  /// Reads the names the business knows its members by.
  Future<Map<String, String>> Function()? names;

  /// Those names, as they were read last.
  Map<String, String> _names = const {};

  /// The VAT inside the business's prices; null where it charges none.
  num? Function()? vatPercent;

  /// The timetable's entry of each course, by its series, with the business it is in and that business's clock.
  final Map<
    String,
    ({String workspaceId, TimetableEntry entry, tz.Location zone})
  >
  _series = {};
  final Map<String, SessionRoster> _rosters = {};
  final Map<String, String> _seriesOf = {};
  final List<_Enrolment> _enrolments = [];
  final Map<String, CourseBooked> _booked = {};
  final Map<String, CourseCancelled> _cancelled = {};

  String get _currency => _money.standaloneInvoiceCommands.currency;

  /// Who asks may book for anyone, as the desk may.
  bool get _booksForAnyone => _book.booksForAnyone?.call() ?? false;

  /// Told which dates of a timetable entry somebody has a place on, so that the timetable refuses to take them away.
  void Function(String entryId, Set<DateTime> dates)? heldDates;

  // ── the dates of a course, from the timetable ──

  /// Takes the course of [entry], put on or changed on the timetable of [workspaceId], whose clock is that of [zone]: a
  /// date somebody has or had a place on stays as it is, and so does one that has begun or would be given at an hour that
  /// is over; the others follow the entry and step over the [closed] days.
  void follow(
    String workspaceId,
    TimetableEntry entry,
    tz.Location zone, {
    Set<DateTime> closed = const {},
  }) {
    final seriesId = entry.courseSeriesId;
    final course = entry.course;
    if (seriesId == null || course == null) return;
    _series[seriesId] = (workspaceId: workspaceId, entry: entry, zone: zone);
    final from = entry.validFrom;
    final dates = entry.retired
        ? const <TimetableOccurrence>[]
        : occurrencesOf(
            entry.draft,
            location: zone,
            from: from,
            // a week more for its first weekday and for each closed day it may step over
            until: DateTime(
              from.year,
              from.month,
              from.day +
                  (course.occurrences + closed.length + 1) *
                      DateTime.daysPerWeek,
            ),
            closed: closed,
            courseSize: course.occurrences,
          );
    bool used(String id) =>
        _rosters[id]!.places.isNotEmpty ||
        _enrolments.any((e) => e.bookings.containsKey(id));
    bool over(DateTime startsAt) => !startsAt.isAfter(_book.now());
    final kept = <String>{};
    for (final (n, date) in dates.indexed) {
      final id = '$seriesId-${n + 1}';
      kept.add(id);
      if (_rosters[id] case final known? when used(id) || over(known.startsAt) || over(date.startsAt)) continue;
      _date(id, workspaceId, entry, date.startsAt.toUtc());
    }
    for (final id in [..._datesOf(seriesId)]) {
      if (kept.contains(id) || used(id) || over(_rosters[id]!.startsAt)) continue;
      _rosters.remove(id);
      _seriesOf.remove(id);
      _book.remove(id);
    }
  }

  /// Puts the date [id] of the course of [entry], from [starts], into the book and beside the rosters.
  void _date(
    String id,
    String workspaceId,
    TimetableEntry entry,
    DateTime starts,
  ) {
    final service = _money.services
        .where((s) => s.id == entry.serviceId)
        .firstOrNull;
    final teacher = (demoSessionPractitioners[workspaceId] ?? const [])
        .where((p) => p.id == entry.practitionerId)
        .firstOrNull;
    final room = (demoSessionRooms[workspaceId] ?? const [])
        .where((r) => r.id == entry.roomId)
        .firstOrNull;
    final ends = starts.add(Duration(minutes: entry.durationMinutes));
    _seriesOf[id] = entry.courseSeriesId!;
    _book.put(
      BookableSession(
        id: id,
        serviceName: service?.name ?? '',
        startsAt: starts,
        endsAt: ends,
        capacity: entry.capacity,
        courseSeriesId: entry.courseSeriesId,
        roomName: room?.name ?? '',
        practitionerId: entry.practitionerId,
        serviceId: entry.serviceId,
        join: _book.sessionOf(id)?.join,
      ),
    );
    _rosters[id] = SessionRoster(
      sessionId: id,
      startsAt: starts,
      endsAt: ends,
      state: RosterSessionState.scheduled,
      service: service?.name ?? '',
      practitioner: teacher?.displayName ?? '',
      room: room?.name,
      capacity: entry.capacity,
      places: const [],
    );
  }

  /// The sessions of the course [seriesId], the earliest first.
  List<String> _datesOf(String seriesId) => [
    for (final MapEntry(:key, :value) in _seriesOf.entries)
      if (value == seriesId) key,
  ]..sort((a, b) => _rosters[a]!.startsAt.compareTo(_rosters[b]!.startsAt));

  /// Those still to come, as the book has them.
  List<BookableSession> _ahead(String seriesId) => [
    for (final id in _datesOf(seriesId))
      if (_book.sessionOf(id) case final s?
          when s.startsAt.isAfter(_money.clock()))
        s,
  ];

  /// The title of the course [seriesId]; '' for one the Demo does not know.
  String titleOf(String seriesId) =>
      _series[seriesId]?.entry.course?.title ?? '';

  /// What the course [seriesId] costs now: its own price, else that of its service.
  int _priceOf(String seriesId) {
    final entry = _series[seriesId]!.entry;
    return entry.course!.priceMinor ??
        _money.services
            .where((s) => s.id == entry.serviceId)
            .firstOrNull
            ?.priceCents ??
        0;
  }

  // ── what a person reads and does ──

  @override
  Future<List<SessionCourse>> courses(
    String workspaceId, {
    String? memberId,
  }) async {
    final who = memberId ?? me?.call() ?? '';
    _names = await names?.call() ?? _names;
    return [
      for (final MapEntry(:key, :value) in _series.entries)
        if (value.workspaceId == workspaceId)
          ?_courseFor(key, value.entry, who),
    ]..sort((a, b) => _startOf(a.id).compareTo(_startOf(b.id)));
  }

  DateTime _startOf(String seriesId) =>
      _rosters[_datesOf(seriesId).first]!.startsAt;

  /// The course [seriesId] as [memberId] may book it; null when it has no date to come and they have nothing in it.
  SessionCourse? _courseFor(
    String seriesId,
    TimetableEntry entry,
    String memberId,
  ) {
    final ahead = entry.retired ? const <BookableSession>[] : _ahead(seriesId);
    final own = _enrolments.where(
      (e) => e.seriesId == seriesId && e.memberId == memberId,
    );
    final mine =
        own.where((e) => e.active).firstOrNull ??
        own.where((e) => e.openMinor != null).lastOrNull;
    if (ahead.isEmpty && mine == null) return null;
    return SessionCourse(
      id: seriesId,
      title: entry.course!.title,
      serviceId: entry.serviceId,
      occurrences: entry.course!.occurrences,
      priceMinor: _priceOf(seriesId),
      currency: _currency,
      vatPercent: vatPercent?.call(),
      join: ahead.firstOrNull?.join ?? SessionJoinMode.direct,
      firstFullAt: _firstFull(ahead, memberId)?.startsAt,
      dates: [
        for (final s in ahead)
          CourseDate(
            sessionId: s.id,
            startsAt: s.startsAt,
            endsAt: s.endsAt,
            placesLeft: s.placesLeft,
          ),
      ],
      enrolment: mine == null
          ? null
          : CourseEnrolment(
              id: mine.id,
              state: mine.active
                  ? CourseEnrolmentState.active
                  : CourseEnrolmentState.cancelled,
              priceMinor: mine.priceMinor,
              currency: _currency,
              openMinor: mine.openMinor,
              paidBy: mine.paidBy,
              cancelDeadline: mine.cancelDeadline,
            ),
    );
  }

  /// The first of [dates] without a place for [memberId], who may have one there already.
  BookableSession? _firstFull(List<BookableSession> dates, String memberId) =>
      dates
          .where((s) => s.placesLeft == 0 && _placeOn(s.id, memberId) == null)
          .firstOrNull;

  RosterPlace? _placeOn(String sessionId, String memberId) =>
      _rosters[sessionId]?.places
          .where((p) => p.memberId == memberId)
          .firstOrNull;

  @override
  Future<CourseBooked> book(
    String workspaceId, {
    required String requestId,
    required String courseSeriesId,
    required String memberId,
    required int agreedMinor,
  }) async {
    if (_booked[requestId] case final done?) return _replayedBooking(done);
    if (memberId != (me?.call() ?? '') && !_booksForAnyone) {
      throw _refused(SessionBookingRefusal.notAllowed);
    }
    final series = _series[courseSeriesId];
    final dates = series == null || series.entry.retired
        ? const <BookableSession>[]
        : _ahead(courseSeriesId);
    if (dates.isEmpty) throw _refused(SessionBookingRefusal.notBookable);
    if (_enrolments.any(
      (e) => e.active && e.seriesId == courseSeriesId && e.memberId == memberId,
    )) {
      throw _refused(SessionBookingRefusal.alreadyBooked);
    }
    if (dates.first.join == SessionJoinMode.request && !_booksForAnyone) {
      throw _refused(SessionBookingRefusal.requestNeeded);
    }
    final price = _priceOf(courseSeriesId);
    if (agreedMinor != price) {
      throw _refused(SessionBookingRefusal.priceChanged, {
        'price_minor': price,
        'currency': _currency,
      });
    }
    _checkWindow(dates.first.startsAt);
    if (_firstFull(dates, memberId) case final full?) {
      throw _refused(SessionBookingRefusal.full, {
        'starts_at': full.startsAt.toUtc().toIso8601String(),
      });
    }
    _names = await names?.call() ?? _names;
    final enrolment = _enrol(
      courseSeriesId,
      dates,
      memberId: memberId,
      person: _names[memberId] ?? '',
    );
    return _booked[requestId] = CourseBooked(
      enrolmentId: enrolment.id,
      sessions: dates.length,
      priceMinor: enrolment.priceMinor,
      currency: _currency,
      openMinor: enrolment.openMinor,
      firstStartsAt: enrolment.firstStartsAt,
      cancelDeadline: enrolment.cancelDeadline,
    );
  }

  /// Refuses a course whose first date, at [starts], may not be booked yet or no longer: the later dates do not count.
  void _checkWindow(DateTime starts) {
    final now = _money.clock();
    if (now.isBefore(
      starts.subtract(
        const Duration(days: SettingDefaults.sessionsBookingOpensDays),
      ),
    )) {
      throw _refused(SessionBookingRefusal.notOpen);
    }
    if (starts.difference(now).inMinutes <
        SettingDefaults.sessionsBookingClosesMinutes) {
      throw _refused(SessionBookingRefusal.closed);
    }
  }

  /// [memberId], named [person], has a place on each of [dates] of the course [seriesId] at its price of now; a place they
  /// have there already is part of the course from here on.
  _Enrolment _enrol(
    String seriesId,
    List<BookableSession> dates, {
    required String memberId,
    required String person,
  }) {
    final enrolment = _Enrolment(
      id: '$seriesId-enrolment-${_enrolments.length + 1}',
      seriesId: seriesId,
      memberId: memberId,
      person: person,
      priceMinor: _priceOf(seriesId),
      firstStartsAt: dates.first.startsAt,
    );
    _enrolments.add(enrolment);
    for (final (n, s) in dates.indexed) {
      final held = _placeOn(s.id, memberId);
      final bookingId = held?.bookingId ?? '${enrolment.id}-${n + 1}';
      enrolment.bookings[s.id] = bookingId;
      _book.placed(s, bookingId: bookingId, memberId: memberId);
      if (held != null) continue;
      _keepPlaces(s.id, [
        ..._rosters[s.id]!.places,
        RosterPlace(
          bookingId: bookingId,
          memberId: memberId,
          person: person,
          state: RosterPlaceState.booked,
        ),
      ]);
    }
    return enrolment;
  }

  /// The date of [instant] on the clock of [zone].
  static DateTime _dayOf(DateTime instant, tz.Location zone) {
    final local = tz.TZDateTime.from(instant, zone);
    return DateTime(local.year, local.month, local.day);
  }

  /// The session [id] with [places], and as many taken in the book.
  void _keepPlaces(String id, List<RosterPlace> places) {
    _rosters[id] = _rosters[id]!.withPlaces(places);
    if (_book.sessionOf(id) case final s?) {
      _book.put(s.withPlaces(taken: places.length, waiting: s.waiting));
    }
    final (:entry, :zone, workspaceId: _) = _series[_seriesOf[id]]!;
    heldDates?.call(entry.id, {
      for (final date in _datesOf(entry.courseSeriesId!))
        if (_rosters[date]!.places.isNotEmpty)
          _dayOf(_rosters[date]!.startsAt, zone),
    });
  }

  @override
  Future<CourseCancelled> cancel(
    String workspaceId, {
    required String requestId,
    required String enrolmentId,
  }) async {
    if (_cancelled[requestId] case final done?) {
      return _replayedCancellation(done);
    }
    final e = _enrolments.where((e) => e.id == enrolmentId).firstOrNull;
    final own = e != null && e.memberId == me?.call();
    if (e == null || !(own || _booksForAnyone)) {
      throw demoSessionRefusal(DkCode.dko09, '{"reason": "unknown"}');
    }
    final now = _money.clock();
    final freed = [
      for (final MapEntry(key: sessionId, value: bookingId)
          in e.bookings.entries)
        if (_rosters[sessionId] case final r? when r.startsAt.isAfter(now))
          if (r.places.any((p) => p.bookingId == bookingId))
            (sessionId: sessionId, bookingId: bookingId),
    ];
    await _end(e, own ? 'person' : 'business');
    for (final f in freed) {
      _book.gaveUp(f.bookingId, late: e.late);
      _free(f.sessionId, f.bookingId);
    }
    return _cancelled[requestId] = CourseCancelled(
      enrolmentId: e.id,
      state: CourseEnrolmentState.cancelled,
      late: e.late,
      side: e.side,
      sessions: freed.length,
      openMinor: e.openMinor,
      currency: _currency,
      creditOpen: !e.priceKept && e.paidBy != null && !e.paidBy!.credited,
    );
  }

  void _free(String sessionId, String bookingId) => _keepPlaces(sessionId, [
    for (final p in _rosters[sessionId]!.places)
      if (p.bookingId != bookingId) p,
  ]);

  /// Ends [e], given up by [side]: owed all the same when the person gives it up late or once it began, else its invoice
  /// is credited.
  Future<void> _end(_Enrolment e, String side) async {
    if (!e.active) return;
    final now = _money.clock();
    e
      ..active = false
      ..side = side
      ..late = side == 'person' && now.isAfter(e.cancelDeadline)
      ..priceKept =
          side == 'person' &&
          (!now.isBefore(e.firstStartsAt) ||
              (e.late && SettingDefaults.sessionsLateCancelCost != 'nothing'));
    final invoice = _money.invoices
        .where((i) => i.id == e.invoiceId)
        .firstOrNull;
    if (e.priceKept || invoice == null) return;
    // answered as credited at once: the credit note is written in the same books just after
    e.paidBy = PlacePaidBy(
      PlacePaidKind.invoice,
      number: e.paidBy?.number,
      credited: true,
    );
    await _money.standaloneInvoiceCommands.issueCreditNote(
      workspaceId: _series[e.seriesId]!.workspaceId,
      invoiceId: invoice.id,
      requestId: 'course-credit-${e.id}',
      lines: [
        for (final c in creditableLines(invoice, _money.invoices))
          (lineId: c.lineId, quantity: c.left.text),
      ],
    );
  }

  // ── one session of a course ──

  /// Why [session] cannot be booked by itself; null when it can: it belongs to no course, or the desk books it.
  PostgrestException? refusalOf(BookableSession session) {
    final seriesId = session.courseSeriesId;
    if (seriesId == null || !_series.containsKey(seriesId) || _booksForAnyone) {
      return null;
    }
    if (session.join == SessionJoinMode.request) {
      return _refused(SessionBookingRefusal.requestNeeded);
    }
    return _refused(SessionBookingRefusal.courseOnly, {
      'course': titleOf(seriesId),
      'course_series_id': seriesId,
    });
  }

  /// The place [bookingId] of [memberId] on one session of a course was booked by itself, by the desk.
  void bookedAlone(
    String sessionId, {
    required String bookingId,
    required String memberId,
  }) {
    final roster = _rosters[sessionId];
    if (roster == null) return;
    final person = _names[memberId] ?? '';
    _keepPlaces(sessionId, [
      ...roster.places,
      RosterPlace(
        bookingId: bookingId,
        memberId: memberId,
        person: person,
        state: RosterPlaceState.booked,
      ),
    ]);
  }

  /// The person gave up the place [bookingId] on one session: the amount of its course stays as it is, and with no place
  /// left the course is given up with it.
  void gaveUpAlone(String sessionId, String bookingId) =>
      _gone(sessionId, bookingId, 'person');

  void _gone(String sessionId, String bookingId, String side) {
    if (!_rosters.containsKey(sessionId)) return;
    _free(sessionId, bookingId);
    final e = _enrolmentOf(bookingId);
    if (e == null) return;
    final left = e.bookings.entries.any(
      (b) =>
          _rosters[b.key]?.places.any((p) => p.bookingId == b.value) ?? false,
    );
    if (!left) unawaited(_end(e, side));
  }

  // ── what the desk reads and does ──

  _Enrolment? _enrolmentOf(String bookingId) =>
      _enrolments.where((e) => e.bookings.containsValue(bookingId)).lastOrNull;

  /// What the whole course of [e] owes and what paid it.
  PlacePayment _paymentOf(_Enrolment e) => PlacePayment(
    currency: _currency,
    openMinor: e.openMinor,
    paidBy: e.paidBy,
    course: titleOf(e.seriesId),
  );

  /// The first session of [e], where a course still owed is counted.
  String _firstSession(_Enrolment e) =>
      _datesOf(e.seriesId).firstWhere(e.bookings.containsKey);

  @override
  Iterable<SessionRoster> get rosters => [
    for (final id in _rosters.keys) rosterOf(id)!,
  ];

  @override
  SessionRoster? rosterOf(String sessionId) {
    final roster = _rosters[sessionId];
    return roster?.withPlaces(
      [
        for (final p in roster.places)
          p.withPayment(switch (_enrolmentOf(p.bookingId)) {
            final e? => _paymentOf(e),
            // a place the desk gave on one session alone has no amount in the Demo
            null => PlacePayment(currency: _currency),
          }),
      ],
      courseOwed: [
        for (final e in _enrolments)
          if (!e.active && e.openMinor != null && _firstSession(e) == sessionId)
            CourseOwed(
              bookingId: e.bookings[sessionId]!,
              memberId: e.memberId,
              person: e.person,
              payment: _paymentOf(e),
            ),
      ],
    );
  }

  @override
  void keep(SessionRoster roster) {
    _rosters[roster.sessionId] = roster;
    _keepPlaces(roster.sessionId, roster.places);
  }

  @override
  Iterable<({SessionRoster session, PlacePayment payment})> get open => [
    for (final e in _enrolments)
      if (e.openMinor != null)
        (session: rosterOf(_firstSession(e))!, payment: _paymentOf(e)),
  ];

  @override
  bool holds(String bookingId) => _enrolmentOf(bookingId) != null;

  @override
  void dropped(String bookingId) {
    final e = _enrolmentOf(bookingId);
    if (e == null) return;
    _book.gaveUp(bookingId, late: false);
    _gone(
      e.bookings.entries.firstWhere((b) => b.value == bookingId).key,
      bookingId,
      'business',
    );
  }

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) async {
    final e = _enrolmentOf(bookingId);
    if (e == null) throw _rosterRefused(SessionRosterRefusal.unknown);
    if (how == SettleHow.pass) {
      throw _rosterRefused(SessionRosterRefusal.courseNoPass, {
        'course': titleOf(e.seriesId),
      });
    }
    if (e.paidBy case final paid?) return paid;
    final open = e.openMinor;
    if (open == null) throw _rosterRefused(SessionRosterRefusal.nothingOpen);
    // one invoice per place in the course, whichever of its sessions the desk settles it from
    final issued = await issueDemoInvoiceLine(
      _money,
      workspaceId,
      requestId: 'course-${e.id}',
      memberId: e.memberId,
      line: (
        description: titleOf(e.seriesId),
        minor: open,
        currency: _currency,
        serviceId: _series[e.seriesId]!.entry.serviceId,
      ),
    );
    e.invoiceId = issued.invoiceId;
    return e.paidBy = PlacePaidBy(PlacePaidKind.invoice, number: issued.number);
  }

  // ── two records of one person ──

  /// The courses [memberId] is in with a session still to come, by the id of their place: what goes with them when two
  /// records are joined.
  List<String> aheadOf(String memberId) => [
    for (final e in _enrolments)
      if (e.active && e.memberId == memberId)
        if (e.bookings.keys.any(
          (id) => _rosters[id]?.startsAt.isAfter(_money.clock()) ?? false,
        ))
          e.id,
  ];

  /// Writes the place [id] in a course for [memberId], named [person]: what is owed for it is theirs from now on. Its
  /// sessions follow one by one with their bookings ([placeMoved]), so one that was held keeps who came.
  void moveEnrolment(String id, String memberId, String person) {
    for (final e in _enrolments.where((e) => e.id == id)) {
      e
        ..memberId = memberId
        ..person = person;
    }
  }

  /// How the place [id] in a course stands: whether it is kept, what is owed and what paid it.
  String enrolmentStands(String id) {
    final e = _enrolments.where((e) => e.id == id).firstOrNull;
    return e == null ? '' : '${e.active} ${e.openMinor} ${e.invoiceId}';
  }

  /// The booking [bookingId] of the session [sessionId] is held by [memberId], named [person], from now on.
  void placeMoved(
    String sessionId,
    String bookingId, {
    required String memberId,
    required String person,
  }) {
    final roster = _rosters[sessionId];
    if (roster == null) return;
    _rosters[sessionId] = roster.withPlaces(
      demoPlacesHeldBy(
        roster.places,
        bookingId,
        memberId: memberId,
        person: person,
      ),
    );
  }

  // ── the Demo's start ──

  /// [memberId], named [person], is in the course [seriesId] when the Demo starts; settled by [invoice] when given.
  void start(
    String seriesId, {
    required String memberId,
    required String person,
    ({String id, String number})? invoice,
  }) {
    final e = _enrol(
      seriesId,
      _ahead(seriesId),
      memberId: memberId,
      person: person,
    );
    if (invoice == null) return;
    e
      ..invoiceId = invoice.id
      ..paidBy = PlacePaidBy(PlacePaidKind.invoice, number: invoice.number);
  }

  static CourseBooked _replayedBooking(CourseBooked a) => CourseBooked(
    enrolmentId: a.enrolmentId,
    sessions: a.sessions,
    priceMinor: a.priceMinor,
    currency: a.currency,
    openMinor: a.openMinor,
    firstStartsAt: a.firstStartsAt,
    cancelDeadline: a.cancelDeadline,
    replayed: true,
  );

  static CourseCancelled _replayedCancellation(CourseCancelled a) =>
      CourseCancelled(
        enrolmentId: a.enrolmentId,
        state: a.state,
        late: a.late,
        side: a.side,
        sessions: a.sessions,
        openMinor: a.openMinor,
        currency: a.currency,
        creditOpen: a.creditOpen,
        replayed: true,
      );

  static PostgrestException _refused(
    SessionBookingRefusal reason, [
    Map<String, Object?> facts = const {},
  ]) => demoSessionRefusal(
    DkCode.dko08,
    jsonEncode({'reason': reason.wire, ...facts}),
  );

  static PostgrestException _rosterRefused(
    SessionRosterRefusal reason, [
    Map<String, Object?> facts = const {},
  ]) => demoSessionRefusal(
    DkCode.dko14,
    jsonEncode({'reason': reason.wire, ...facts}),
  );
}
