// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's read model: a session row as the server writes it, the columns a week is drawn in
// (the rooms or the practitioners, a retired one only while a session names it, the online column for rooms), and the
// Demo's week made from its timetable as the server makes it.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioClassId;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/supabase_session_booking.dart' show plannedSessionOf;
import 'package:deskilo/features/sessions/data/timetable_session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

PlannedSession _session(String id, {String? room = 'demo-room-studio', String practitioner = 'demo-practitioner-ines'}) =>
    PlannedSession(
      id: id,
      serviceId: 'yoga',
      serviceName: 'Yoga',
      practitionerId: practitioner,
      roomId: room,
      startsAt: DateTime.utc(2026, 12, 8, 8, 30),
      endsAt: DateTime.utc(2026, 12, 8, 9, 30),
      capacity: 12,
    );

void main() {
  final rooms = demoSessionRooms['ws-1']!;
  final practitioners = demoSessionPractitioners['ws-1']!;

  test('a session row is read as the server writes it, an unknown state as unknown', () {
    final s = plannedSessionOf(const {
      'id': 's1',
      'service_id': 'svc',
      'practitioner_id': 'p1',
      'room_id': null,
      'starts_at': '2026-12-08T08:30:00+00:00',
      'ends_at': '2026-12-08T09:30:00+00:00',
      'capacity': 12,
      'state': 'held_for_payment',
      'revision': 3,
      'services': {'name': 'Yoga'},
    });
    expect(s.serviceName, 'Yoga');
    expect(s.roomId, isNull);
    expect(s.state, PlannedSessionState.heldForPayment);
    expect(s.revision, 3);
    expect(PlannedSessionState.of('postponed'), PlannedSessionState.unknown);
    expect(PlannedSessionState.cancelled.isOff, isTrue);
    expect(PlannedSessionState.scheduled.isOff, isFalse);
  });

  test('by room: the rooms in use by name, the retired one left out while no session names it', () {
    final columns = planColumnsOf(
      PlanColumnSource.rooms,
      rooms: rooms,
      practitioners: practitioners,
      sessions: [_session('a')],
    );
    expect(columns.map((c) => c.name), ['Studio Lumière', 'Cabine 2']);
  });

  test('by room: a retired room a session still names shows, and the online sessions get their column last', () {
    final columns = planColumnsOf(
      PlanColumnSource.rooms,
      rooms: rooms,
      practitioners: practitioners,
      sessions: [_session('a', room: 'demo-room-old'), _session('b', room: null)],
    );
    expect(columns.map((c) => c.id), ['demo-room-studio', 'demo-room-cabin', 'demo-room-old', null]);
    expect(columns.last.online, isTrue);
  });

  test('by practitioner: one column each, no online column; a session stands in its practitioner\'s', () {
    final columns = planColumnsOf(
      PlanColumnSource.practitioners,
      rooms: rooms,
      practitioners: practitioners,
      sessions: [_session('b', room: null, practitioner: 'demo-practitioner-tom')],
    );
    // #3637 -- Léa gives the Demo's massage as an appointment
    expect(columns.map((c) => c.id), ['demo-practitioner-ines', 'demo-practitioner-tom', 'demo-practitioner-lea']);
    expect(planColumnIdOf(PlanColumnSource.practitioners, _session('b', practitioner: 'demo-practitioner-tom')),
        'demo-practitioner-tom');
  });

  test('a session naming a resource the list does not hold still has a column', () {
    final columns = planColumnsOf(
      PlanColumnSource.rooms,
      rooms: const [],
      practitioners: const [],
      sessions: [_session('a', room: 'elsewhere')],
    );
    expect(columns.single.id, 'elsewhere');
  });

  test('the Demo week is the sessions its timetable makes: Yoga on Tuesday 9:30 and Thursday 18:30, Paris time', () async {
    final paris = workspaceLocationOf('Europe/Paris');
    final today = DateTime(2026, 12, 4);
    final plan = TimetableSessionPlan(
      timetable: InMemorySessionTimetable(
        today: () => today,
        location: () => paris,
        entries: demoSessionTimetable(today),
      ),
      location: () => paris,
      serviceName: (ws, id) async => id == demoStudioClassId ? 'Yoga' : id,
    );
    // the week of Monday 7 December
    final from = tz.TZDateTime(paris, 2026, 12, 7);
    final to = tz.TZDateTime(paris, 2026, 12, 14);
    final all = await plan.sessions('ws-1', from: from, to: to);
    // beside Yoga: Yoga flow four times, Pilates five and Barre three
    expect(all, hasLength(2 + 4 + 5 + 3));
    final week = [for (final s in all) if (s.serviceName == 'Yoga') s];
    expect(week, hasLength(2));
    final walls = [for (final s in week) tz.TZDateTime.from(s.startsAt, paris)];
    expect([for (final w in walls) (w.weekday, w.hour, w.minute)], [(2, 9, 30), (4, 18, 30)]);
    expect(week.every((s) => s.roomId == 'demo-room-studio' && s.serviceName == 'Yoga'), isTrue);
    expect(week.map((s) => s.id).toSet(), hasLength(2), reason: 'one id per session');
    // nothing before the week or after it
    expect(await plan.sessions('ws-1', from: from, to: from.add(const Duration(hours: 9))), isEmpty);
  });
}
