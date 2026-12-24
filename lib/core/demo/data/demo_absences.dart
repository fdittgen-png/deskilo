// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time people of a Demo business are away, and what follows from it: one store for each business, kept while a visitor
// changes whom they look through. A request is one of the business's events, so whoever decides finds it under What needs
// you, and the answer changes the absence. The reason stays in the store and is in no event. A request for a substitute is
// an event in the same way; its answer changes no session, as on the server.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/sessions/data/in_memory_member_absences.dart';
import 'package:deskilo/features/sessions/domain/member_absences.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart' show WeeklyHours;
import 'package:deskilo/features/sessions/domain/session_substitute.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../codes/dk_code.dart';
import '../demo_space_ids.dart';
import '../seed/demo_course_features.dart';
import '../seed/demo_session_seed.dart';
import 'demo_class_week.dart';
import 'demo_money.dart';
import 'demo_sessions.dart';
import 'event_repository.dart';

/// The absences of one Demo business, by its classes.
final _stores = Expando<DemoMemberAbsences>('demo absences');

/// The absences of one business of the Demo, kept from one reader to the next.
class DemoMemberAbsences extends InMemoryMemberAbsences {
  DemoMemberAbsences({
    required super.now,
    required super.reader,
    required super.practitionerOf,
    required super.middayOf,
    required super.startOf,
    required super.dayOf,
    required super.starting,
  });

  /// Told when a request is filed or taken back, and when one is answered, so that the open pages read them again.
  void Function()? filed;
  void Function()? answered;
}

/// The absences of the business whose money is [money]: Studio Brighton starts with Dalia's approved half day, every other
/// business with none. Who reads them is told by the page that asks.
DemoMemberAbsences demoAbsenceStoreOf(DemoMoney money) => _stores[demoClassesOf(money)] ??= _made(money);

/// The store of [money], over the business's own calendar, people and requests.
DemoMemberAbsences _made(DemoMoney money) {
  final week = demoClassesOf(money);
  final calendar = _BusinessCalendar(week.zone);
  DateTime? midday(String memberId, DateTime day) => calendar.middle(
    demoSessionPractitioners[week.workspaceId]?.where((p) => p.memberId == memberId && !p.retired).firstOrNull?.hours ?? const [],
    day,
  );
  final store = DemoMemberAbsences(
    now: money.clock,
    reader: () => (memberId: '', manages: false, plans: false, decides: false),
    practitionerOf: (memberId) => demoPractitionerOf(week.workspaceId, memberId),
    middayOf: midday,
    startOf: calendar.at,
    dayOf: calendar.dayOf,
    starting: [if (week.workspaceId == demoStudioSpaceId) _daliasHalfDay(calendar, calendar.dayOf(money.clock()), midday)],
  );
  if (money.eventRepository case final events?) _wireRequests(store, events, week.workspaceId, money.clock);
  return store;
}

/// Dalia's Saturday morning of [today]'s week, approved: until the middle of her hours, when her class on request starts.
KeptAbsence _daliasHalfDay(_BusinessCalendar calendar, DateTime today, DateTime? Function(String, DateTime) midday) {
  final saturday = DateTime(today.year, today.month, today.day - today.weekday + DateTime.saturday);
  return (
    absence: MemberAbsence(
      id: 'demo-absence-dalia',
      memberId: demoStudioDaliaMemberId,
      state: AbsenceState.approved,
      startsAt: calendar.at(saturday),
      endsAt: midday(demoStudioDaliaMemberId, saturday),
      firstDay: saturday,
      lastDay: saturday,
    ),
    kind: AbsenceKind.leave,
  );
}

/// Files what [store] is asked as events of [workspaceId], and lets their answers change it.
void _wireRequests(DemoMemberAbsences store, FakeEventRepository events, String workspaceId, DateTime Function() now) {
  /// The absence of this store that [e] is about.
  String? absenceOf(WorkspaceEvent e) => switch (e.payload['absence_id']) {
    final String id when e.type == EventType.memberAbsence && store.keeps(id) => id,
    _ => null,
  };
  store
    ..onAsked = (asked, {required lastDay, required until, required extended}) {
      final id = 'demo-absence-asked-${events.events.length + 1}';
      events.events.add(
        WorkspaceEvent(
          id: id,
          workspaceId: workspaceId,
          type: EventType.memberAbsence,
          action: EventAction.submitted,
          actorMemberId: store.reader().memberId,
          subjectMemberId: asked.memberId,
          payload: {
            'absence_id': asked.id,
            'starts_at': asked.startsAt.toUtc().toIso8601String(),
            'ends_at': until.toUtc().toIso8601String(),
            'first_day': absenceDay(asked.firstDay!),
            'last_day': absenceDay(lastDay),
            'extends': extended,
          },
          status: EventStatus.pending,
          createdAt: now(),
        ),
      );
      store.filed?.call();
      return id;
    }
    ..onUnasked = (absenceId) {
      for (final (i, e) in events.events.indexed) {
        if (!e.isPending || absenceOf(e) != absenceId) continue;
        events.events[i] = e.copyWith(
          status: EventStatus.withdrawn,
          decidedAt: now(),
          payload: {...e.payload, 'withdrawn_by': store.reader().memberId},
        );
      }
      store.filed?.call();
    };
  // the business's other stores follow a decision too: theirs first, as they were wired first
  final (decided, withdrawn) = (events.onDecided, events.onWithdrawn);
  events
    ..onDecided = (e, {required accepted}) async {
      await decided?.call(e, accepted: accepted);
      if (absenceOf(e) case final id?) {
        store
          ..decide(id, approve: accepted)
          ..answered?.call();
      }
    }
    ..onWithdrawn = (e) {
      withdrawn?.call(e);
      if (absenceOf(e) case final id?) {
        store
          ..takeBack(id)
          ..answered?.call();
      }
    };
}

/// The calendar of a business in its own zone, whatever zone the device keeps.
class _BusinessCalendar {
  const _BusinessCalendar(this.zone);

  final tz.Location zone;

  /// The instant [minutes] after [day] begins, by the clock on the wall there.
  DateTime at(DateTime day, [int minutes = 0]) => DateTime.fromMillisecondsSinceEpoch(
    tz.TZDateTime(zone, day.year, day.month, day.day, 0, minutes).millisecondsSinceEpoch,
    isUtc: true,
  );

  /// The day [instant] falls on there.
  DateTime dayOf(DateTime instant) {
    final wall = tz.TZDateTime.from(instant, zone);
    return DateTime(wall.year, wall.month, wall.day);
  }

  /// The moment half of the [hours] worked on [day] is over; null on a day without hours.
  DateTime? middle(List<WeeklyHours> hours, DateTime day) {
    final worked = [for (final h in hours) if (h.weekday == day.weekday) h]
      ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    var left = worked.fold<int>(0, (sum, h) => sum + h.endMinute - h.startMinute) ~/ 2;
    for (final h in worked) {
      final length = h.endMinute - h.startMinute;
      if (length >= left) return at(day, h.startMinute + left);
      left -= length;
    }
    return null;
  }
}

/// The sessions of [money]'s business that [memberId] leads between [from] and [to] and that are still to come: classes,
/// course dates and [appointments]. [nameOf] names who is booked, and is null for a reader who may not see them.
Future<List<TouchedSession>> demoSessionsTouched(
  DemoMoney money,
  DemoAppointments? appointments, {
  required String memberId,
  required DateTime from,
  required DateTime? to,
  required String Function(String memberId)? nameOf,
}) async {
  final week = demoClassesOf(money);
  final me = demoPractitionerOf(week.workspaceId, memberId);
  if (me == null) return const [];
  // the appointments are booked the first time somebody reads them
  await appointments?.clientsOf(week.workspaceId, me);
  await week.book.refresh();
  final store = demoAbsenceStoreOf(money);
  final memberOf = {for (final p in demoSessionPractitioners[week.workspaceId] ?? const <SessionPractitioner>[]) p.id: p.memberId};
  bool here(SessionLeader l, BookableSession s) =>
      l.teaches && l.practitionerId != me && !store.isAway(memberOf[l.practitionerId] ?? '', s.startsAt, s.endsAt);
  final touched = <TouchedSession>[];
  for (final s in week.book.offered) {
    final leaders = s.leaders.isEmpty ? [SessionLeader(s.practitionerId)] : s.leaders;
    final mine = leaders.where((l) => l.practitionerId == me).firstOrNull;
    if (mine == null || !s.endsAt.isAfter(money.clock())) continue;
    if (!s.endsAt.isAfter(from) || !(to == null || s.startsAt.isBefore(to))) continue;
    final places = [
      for (final p in week.book.placesOf(s, currency: '', nameOf: nameOf ?? (_) => ''))
        if (p.state == RosterPlaceState.booked || p.state == RosterPlaceState.held) p,
    ];
    touched.add(
      TouchedSession(
        sessionId: s.id,
        kind: s.appointment
            ? TouchedKind.appointment
            : s.courseSeriesId == null
            ? TouchedKind.lesson
            : TouchedKind.course,
        service: s.serviceName,
        startsAt: s.startsAt,
        endsAt: s.endsAt,
        practitionerId: me,
        teaches: mine.teaches,
        otherTeacher: leaders.any((l) => here(l, s)),
        booked: places.length,
        people: nameOf == null ? null : [for (final p in places) (bookingId: p.bookingId, memberId: p.memberId, person: p.person)],
      ),
    );
  }
  return touched..sort((a, b) => a.startsAt.compareTo(b.startsAt));
}

/// Asks for a substitute as the server does, over the business's events: the request waits there for whoever plans, and
/// one person asks once for a session while nobody has answered.
class DemoSessionSubstitute implements SessionSubstitutePort {
  const DemoSessionSubstitute(this._roster, this._events, {required this.me, this.filed});

  final DemoSessionRoster _roster;
  final FakeEventRepository _events;

  /// The member who asks.
  final String Function() me;

  /// Told once a request is filed, so that the pages read it.
  final void Function()? filed;

  @override
  Future<SubstituteAnswer> ask(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String note,
  }) async {
    final session = _roster.ownSession(sessionId);
    if (session == null) throw _refused(SessionRosterRefusal.unknown);
    final text = note.trim();
    if (text.length > substituteNoteMaxLength) throw _refused(SessionRosterRefusal.note);
    final id = 'substitute-$requestId';
    if (_events.events.where((e) => e.id == id).firstOrNull case final done?) {
      if ((done.payload['session_id'], done.payload['note']) != (sessionId, text)) {
        throw const PostgrestException(message: 'refused', code: DkCode.dko10, details: '{"reason": ""}');
      }
      return SubstituteAnswer(sessionId: sessionId, eventId: id, replayed: true);
    }
    if (session.state != RosterSessionState.scheduled) throw _refused(SessionRosterRefusal.notScheduled);
    if (!session.startsAt.isAfter(_roster.now())) throw _refused(SessionRosterRefusal.started);
    bool asks(WorkspaceEvent e) =>
        e.type == EventType.sessionSubstitute && e.isPending && e.actorMemberId == me() && e.payload['session_id'] == sessionId;
    if (_events.events.any(asks)) throw _refused(SessionRosterRefusal.asked);
    _events.events.add(
      WorkspaceEvent(
        id: id,
        workspaceId: workspaceId,
        type: EventType.sessionSubstitute,
        action: EventAction.submitted,
        actorMemberId: me(),
        subjectMemberId: me(),
        payload: {
          'session_id': sessionId,
          'service': session.service,
          'starts_at': session.startsAt.toUtc().toIso8601String(),
          'ends_at': session.endsAt.toUtc().toIso8601String(),
          'note': text,
        },
        status: EventStatus.pending,
        createdAt: _roster.now(),
      ),
    );
    filed?.call();
    return SubstituteAnswer(sessionId: sessionId, eventId: id);
  }

  /// Refused by the server's rule [reason].
  static PostgrestException _refused(SessionRosterRefusal reason) =>
      PostgrestException(message: 'refused', code: DkCode.dko14, details: '{"reason": "${reason.wire}"}');
}
