// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630, #3632, #3633 -- the Demo's sessions: the reference business's rooms and practitioners (a service is offered as a
// session when the money fake's service says so), its bookings, one book per business on the Demo's clock, and the
// passes and memberships it sells, and what a person holds of them.
//
// #3631 (studio S2) -- its timetable, in memory: the sessions are made from the business's day in its zone, starting
// from the Demo's own timetable, Yoga twice a week.
//
// #3632 (studio S3) -- the Demo's session bookings, as 1078 keeps them: the next two weeks of the reference
// business's classes, a place per booking up to the class's size, a waiting list behind it, a freed place going to
// the first person waiting, a cancellation after the deadline marked late, and the same request answering the same
// booking. Whoever reads their bookings the first time finds each state once: booked, waiting, a place given to them
// from the list, cancelled in time and cancelled late.

import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../calendar/calendar_item.dart';
import '../../codes/dk_code.dart';
import '../../ids/request_id.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../demo_clock.dart' show demoAt, demoDateOf;
import '../demo_table.dart';
import '../seed/demo_session_seed.dart';
import 'demo_money.dart';
import 'money/demo_use_catalogue.dart' show demoUseCatalogueOverride;


/// The overrides of the sessions in the business whose money is [money] and whose time zone is named by [zone].
List<Override> demoSessionOverrides(
  DemoMoney Function(Ref ref) money,
  String? Function(Ref ref) zone,
) => [
  sessionResourceRepositoryProvider.overrideWith(
    (ref) => InMemorySessionResources(
      rooms: demoSessionRooms,
      practitioners: demoSessionPractitioners,
      offered: (ws, id) async =>
          (await money(ref).commercialTerms.fetchServices(
            ws,
            includeInactive: true,
          )).any((s) => s.id == id && s.session.offered),
    ),
  ),
  sessionBookingPortProvider.overrideWith(
    (ref) => _demoSessionBookingOf(money(ref), money(ref).clock),
  ),
  // #3635 -- today's rosters: a class under way with each state once
  sessionRosterPortProvider.overrideWith((ref) {
    final clock = money(ref).clock;
    final seed = demoSessionRosters(clock());
    return InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: clock);
  }),
  // #3633 -- the passes and memberships the studio sells
  sessionProductRepositoryProvider.overrideWith(
    (ref) => InMemorySessionProducts(products: demoSessionProducts),
  ),
  sessionTimetableRepositoryProvider.overrideWith(
    (ref) => InMemorySessionTimetable(
      today: money(ref).clock,
      location: () => workspaceLocationOf(zone(ref) ?? 'UTC'),
      entries: demoSessionTimetable(money(ref).clock()),
      booked: demoSessionBooked(money(ref).clock()),
      dates: demoSessionDateChanges(money(ref).clock()),
    ),
  ),
  // #4690 1b -- no class room is placed on the Demo's plan yet (step 6): no room is booked
  roomBookedSpansProvider.overrideWith((ref, week) async => const []),
  // #3636 -- the planner's week: the sessions the Demo's timetable makes, named by the money fake's services
  sessionPlanReaderProvider.overrideWith(
    (ref) => TimetableSessionPlan(
      timetable: ref.watch(sessionTimetableRepositoryProvider),
      location: () => workspaceLocationOf(zone(ref) ?? 'UTC'),
      dateChanges: switch (ref.watch(sessionTimetableRepositoryProvider)) {
        final InMemorySessionTimetable t => t.dateChangesOf,
        _ => null,
      },
      serviceName: (ws, id) async =>
          (await money(ref).commercialTerms.fetchServices(ws, includeInactive: true))
              .where((s) => s.id == id)
              .firstOrNull
              ?.name ??
          '',
    ),
  ),
  // #3636 -- the planner's drafts, published onto the Demo's timetable
  sessionChangeSetPortProvider.overrideWith(
    (ref) => switch (ref.watch(sessionTimetableRepositoryProvider)) {
      final InMemorySessionTimetable t => InMemorySessionChangeSets(t),
      _ => throw StateError('the Demo keeps its timetable in memory'),
    },
  ),
  // #4718 -- the business's one catalogue: its coworking passes and shares beside the studio's products
  demoUseCatalogueOverride(money, (ref, ws) async => [
    for (final p in await ref.read(sessionProductRepositoryProvider).products(ws))
      (id: p.id, kind: p.kind.wire, name: p.name, priceMinor: p.priceMinor, currency: p.currency, active: p.active,
       sessions: p.sessions, validityDays: p.validityDays, quota: p.quota, quotaPeriod: p.quotaPeriod?.name),
  ]),
  // #3633 -- what each person holds in the reference business
  sessionHoldingsPortProvider.overrideWith((ref) {
    final now = money(ref).clock();
    return InMemorySessionHoldings((_, _) => demoSessionHoldings(DateTime(now.year, now.month, now.day)));
  }),
];

/// The room a Demo class is held in and the teacher who gives it.
typedef _Where = ({String room, String practitionerId});

const _Where _lumiere = (room: 'Studio Lumière', practitionerId: 'demo-practitioner-ines');
const _Where _cabine = (room: 'Cabine 2', practitionerId: 'demo-practitioner-tom');

/// Hours before a class its booking is cancelled in time (the default of `sessions.cancel_deadline_hours`).
const _cancelHours = 12;

/// #3634 -- minutes before a class a person may check in from the app (the default of
/// `sessions.self_check_in_minutes`, 1097).
const _selfCheckInMinutes = 15;

@visibleForTesting
class DemoSessionBooking implements SessionBookingPort {
  DemoSessionBooking(DateTime Function() now) : _now = now {
    // #4816 -- the business's day and wall clock (#2327's demoAt), never the device's: a browser on another zone
    // would draw a 09:00 class at 18:00 and an 18:00 one at 03:00
    final day = demoDateOf(_now());
    DateTime at(int d, int hour, [int minute = 0]) => demoAt(day.year, day.month, day.day + d, hour, minute);
    for (var d = 1; d <= 14; d++) {
      _session(
        'yoga-$d',
        'Yoga flow',
        at(d, 9),
        (capacity: 12, taken: 4 + d % 5, waiting: 0),
        at: _lumiere,
      );
      _session(
        'pilates-$d',
        'Pilates',
        at(d, 18),
        (capacity: 6, taken: 6, waiting: d % 3),
        at: _cabine,
      );
      if (d.isEven) {
        _session(
          'barre-$d',
          'Barre',
          at(d, 12, 30),
          (capacity: 8, taken: 2, waiting: 0),
          at: _lumiere,
        );
      }
    }
  }

  final DateTime Function() _now;
  final DemoTable<BookableSession> _sessions = DemoTable((s) => s.id);
  final DemoTable<({MySessionBooking booking, String memberId})> _bookings =
      DemoTable((b) => b.booking.id);
  final Map<String, SessionBookingAnswer> _answers = {};
  final Set<String> _seeded = {};

  void _session(
    String id,
    String name,
    DateTime start,
    ({int capacity, int taken, int waiting}) seats, {
    _Where at = (room: '', practitionerId: ''),
  }) {
    _put(
      BookableSession(
        id: 'demo-session-$id',
        serviceName: name,
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        capacity: seats.capacity,
        taken: seats.taken,
        waiting: seats.waiting,
        roomName: at.room,
        practitionerId: at.practitionerId,
      ),
    );
  }

  BookableSession _of(String sessionId) =>
      _sessions.byId(sessionId) ??
      (throw _refused(DkCode.dko08, SessionBookingRefusal.notBookable.wire));

  void _put(BookableSession s) => _sessions.upsert(s);

  /// Each state once for [memberId], the first time their bookings are read.
  void _seed(String memberId) {
    if (!_seeded.add(memberId)) return;
    void keep(
      String session,
      SessionBookingState state, {
      int? position,
      bool late = false,
      DateTime? deadline,
    }) => _bookings.add((
      memberId: memberId,
      booking: MySessionBooking(
        id: _bookings.nextId('booking'),
        sessionId: 'demo-session-$session',
        state: state,
        waitingPosition: position,
        cancelDeadline:
            deadline ??
            _of('demo-session-$session').startsAt
                .subtract(const Duration(hours: _cancelHours)),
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

  /// #3636 -- [memberId]'s classes as `calendar_items` answers them: the ones booked, waited for, offered or held,
  /// never a cancelled one.
  List<CalendarItem> calendarOf(String memberId) {
    _seed(memberId);
    return [
      for (final b in _bookings)
        if (b.memberId == memberId && b.booking.state != SessionBookingState.cancelled)
          if (_sessions.byId(b.booking.sessionId) case final s?)
            CalendarItem(
              kind: CalendarKind.session,
              id: b.booking.id,
              at: s.startsAt,
              until: s.endsAt,
              memberId: memberId,
              title: s.serviceName,
              status: b.booking.state.wire,
              link: SessionLink(s.id),
            ),
    ];
  }

  /// #3634 -- [memberId]'s bookings as `my_sessions_page_v1` answers them in the business [workspaceId] named
  /// [workspaceName]: every state, the check-in open as the server opens it for a check-in from Me.
  List<MySessionItem> mineOf(String memberId, {required String workspaceId, required String workspaceName}) {
    _seed(memberId);
    final now = _now();
    return [
      for (final b in _bookings)
        if (b.memberId == memberId)
          if (_sessions.byId(b.booking.sessionId) case final s?)
            MySessionItem(
              id: b.booking.id,
              workspaceId: workspaceId,
              workspaceName: workspaceName,
              sessionId: s.id,
              serviceId: s.id,
              serviceName: s.serviceName,
              practitionerName: '',
              roomName: s.roomName,
              startsAt: s.startsAt,
              endsAt: s.endsAt,
              state: b.booking.state,
              stateWire: b.booking.state.wire,
              memberId: memberId,
              canCheckIn:
                  (b.booking.state == SessionBookingState.booked || b.booking.state == SessionBookingState.held) &&
                  !now.isBefore(s.startsAt.subtract(const Duration(minutes: _selfCheckInMinutes))) &&
                  now.isBefore(s.endsAt),
              waitingPosition: b.booking.waitingPosition,
              offeredUntil: b.booking.offeredUntil,
              cancelDeadline: b.booking.cancelDeadline,
            ),
    ];
  }

  @override
  Future<List<BookableSession>> upcoming(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => [
    for (final s in [
      ..._sessions,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt)))
      if (!s.startsAt.isBefore(from) && s.startsAt.isBefore(to)) s,
  ];

  /// #4689 -- as `session_teachers_v1`: the reference business's practitioners who agreed to be shown, and not retired.
  @override
  Future<Map<String, String>> teachers(String workspaceId) async => {
    for (final p in demoSessionPractitioners[workspaceId] ?? const <SessionPractitioner>[])
      if (p.publicConsent && !p.retired) p.id: p.displayName,
  };

  @override
  Future<List<MySessionBooking>> bookingsOf(
    String workspaceId,
    String memberId,
  ) async {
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
    final mine = _bookings
        .where(
          (b) => b.memberId == memberId && b.booking.sessionId == sessionId,
        )
        .map((b) => b.booking);
    if (mine.any(
      (b) => b.state.holdsPlace || b.state == SessionBookingState.waiting,
    )) {
      throw _refused(DkCode.dko08, SessionBookingRefusal.clash.wire);
    }
    final full = s.placesLeft == 0;
    final booking = MySessionBooking(
      id: _bookings.nextId('booking'),
      sessionId: sessionId,
      state: full ? SessionBookingState.waiting : SessionBookingState.booked,
      waitingPosition: full ? s.waiting + 1 : null,
      cancelDeadline: s.startsAt.subtract(const Duration(hours: _cancelHours)),
    );
    _bookings.add((memberId: memberId, booking: booking));
    _put(
      full
          ? s.withPlaces(taken: s.taken, waiting: s.waiting + 1)
          : s.withPlaces(taken: s.taken + 1, waiting: s.waiting),
    );
    return _answers[requestId] = SessionBookingAnswer(
      bookingId: booking.id,
      state: booking.state,
      waitingPosition: booking.waitingPosition,
    );
  }

  @override
  Future<SessionBookingAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String bookingId,
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final i = _bookings.indexOfId(bookingId);
    if (i < 0) throw _refused(DkCode.dko09, 'unknown');
    final (:booking, :memberId) = _bookings[i];
    final late = booking.lateAt(_now());
    if (booking.state != SessionBookingState.cancelled) {
      final s = _of(booking.sessionId);
      // a freed place goes to the first person waiting (the Demo counts the others, it does not name them)
      _put(
        booking.state.holdsPlace
            ? s.withPlaces(
                taken: s.waiting > 0 ? s.taken : s.taken - 1,
                waiting: s.waiting > 0 ? s.waiting - 1 : 0,
              )
            : s.withPlaces(
                taken: s.taken,
                waiting: s.waiting > 0 ? s.waiting - 1 : 0,
              ),
      );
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
    return _answers[requestId] = SessionBookingAnswer(
      bookingId: bookingId,
      state: SessionBookingState.cancelled,
      late: late,
    );
  }

  static SessionBookingAnswer _replay(SessionBookingAnswer a) =>
      SessionBookingAnswer(
        bookingId: a.bookingId,
        state: a.state,
        waitingPosition: a.waitingPosition,
        late: a.late,
        replayed: true,
      );

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(
        message: 'refused',
        code: code,
        details: '{"reason": "$reason"}',
      );
}

final _books = Expando<DemoSessionBooking>('demo session bookings');

/// #3636 -- the classes [memberId] holds in the Demo business whose money is [money], for its calendar.
List<CalendarItem> demoSessionCalendar(DemoMoney money, String memberId) =>
    _demoSessionBookingOf(money, money.clock).calendarOf(memberId);

/// #3634 -- Me's sessions in the Demo, read and acted on: [memberId]'s bookings of the reference business's classes ([workspaceId], whose
/// money is [money]), named and zoned as its workspace row says.
List<Override> demoMySessionsOverride(DemoMoney money, String Function() memberId, String workspaceId, {
  required String Function(String workspaceId) nameOf,
  required String? Function(String workspaceId) zoneOf,
}) => [
  classDirectoryProvider.overrideWith((ref, selected) => _DemoDirectory(
    _demoSessionBookingOf(money, money.clock), selected ?? workspaceId, nameOf, memberId, manager: selected != null,
  )),
  mySessionsRepositoryProvider.overrideWithValue(InMemoryMySessions(
    items: () => _demoMySessions(money, memberId(), workspaceId: workspaceId, workspaceName: nameOf(workspaceId)),
    zoneOf: zoneOf,
  )),
  // a place waited for is given back or taken in the same book the class page uses
  mySessionBookingPortProvider.overrideWith((ref, source) => _demoSessionBookingOf(money, money.clock)),
];

/// #3634 -- [memberId]'s bookings in the Demo business [workspaceId] whose money is [money], for Me.
List<MySessionItem> _demoMySessions(
  DemoMoney money,
  String memberId, {
  required String workspaceId,
  required String workspaceName,
}) => _demoSessionBookingOf(money, money.clock)
    .mineOf(memberId, workspaceId: workspaceId, workspaceName: workspaceName);

/// The bookings of one Demo business ([owner], its money): one book for the session, on the Demo's clock.
DemoSessionBooking _demoSessionBookingOf(
  Object owner,
  DateTime Function() now,
) => _books[owner] ??= DemoSessionBooking(now);

final _audiences = Expando<Map<String, String>>('class audiences');

class _DemoDirectory implements ClassDirectory {
  _DemoDirectory(this.book, this.ws, this.name, this.member, {required this.manager});
  final DemoSessionBooking book;
  final String ws;
  final String Function(String) name;
  final String Function() member;
  final bool manager;

  Map<String, String> get choices => _audiences[book] ??= {};
  bool get enabled => choices['$ws/workspace'] == 'on';
  bool get teacher => choices['$ws/teacher'] == 'on';

  @override
  Future<ClassRow> read(int offset, {String? booking}) async {
    final bookings = await book.bookingsOf(ws, member());
    final now = book._now();
    final classes = await book.upcoming(ws, from: now, to: now.add(const Duration(days: 15)));
    final rows = <ClassRow>[];
    for (final s in classes) {
      final mine = bookings.where((b) => b.sessionId == s.id && b.state != SessionBookingState.cancelled).firstOrNull;
      if (booking != null && mine?.id != booking) continue;
      final audience = choices['$ws/${s.id}'] ?? 'off';
      if (!manager && audience == 'off' && mine == null) continue;
      rows.add({
        'id': s.id, 'workspace': ws, 'name': name(ws), 'service': s.serviceName,
        'start': s.startsAt.toIso8601String(), 'end': s.endsAt.toIso8601String(),
        'capacity': s.capacity, 'left': s.capacity - s.taken, 'public': enabled && teacher,
        'audience': audience, 'booking': mine?.id, 'state': mine?.state.wire,
        'deadline': mine?.cancelDeadline?.toIso8601String(),
      });
    }
    return {
      'configure': manager, 'enabled': enabled, 'items': rows.skip(offset).take(51).toList(),
      'teachers': <ClassRow>[
        if (!manager && booking == null) {'id': 'teacher', 'workspace': ws, 'name': name(ws), 'enabled': teacher},
      ],
    };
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
}
