// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's week made from a timetable kept in memory (the Demo's, and the tests'): the sessions
// its entries make, walked as the server makes them (occurrencesOf, as session_generate in 1074), so the planner, the
// timetable's preview and the classes agree on one week.
import 'package:timezone/timezone.dart' as tz;

import '../domain/session_plan.dart';
import '../domain/session_timetable.dart';

class TimetableSessionPlan implements SessionPlanReader {
  /// [timetable] holds the entries; [location] is the business's zone; [serviceName] names a service by its id.
  TimetableSessionPlan({
    required this.timetable,
    required this.location,
    required this.serviceName,
  });

  final SessionTimetableRepository timetable;
  final tz.Location Function() location;
  final Future<String> Function(String workspaceId, String serviceId) serviceName;

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async {
    final zone = location();
    DateTime dateOf(DateTime instant) {
      final wall = tz.TZDateTime.from(instant, zone);
      return DateTime(wall.year, wall.month, wall.day);
    }

    final first = dateOf(from);
    final last = dateOf(to.subtract(const Duration(microseconds: 1)));
    final names = <String, String>{};
    final out = <PlannedSession>[];
    for (final entry in await timetable.entries(workspaceId)) {
      if (entry.retired) continue;
      final name = names[entry.serviceId] ??= await serviceName(workspaceId, entry.serviceId);
      for (final o in occurrencesOf(entry.draft, location: zone, from: first, until: last)) {
        if (o.startsAt.isBefore(from) || !o.startsAt.isBefore(to)) continue;
        out.add(
          PlannedSession(
            id: '${entry.id}@${o.recurrenceDate.toIso8601String().substring(0, 10)}',
            serviceId: entry.serviceId,
            serviceName: name,
            practitionerId: entry.practitionerId,
            roomId: entry.roomId,
            startsAt: o.startsAt,
            endsAt: o.endsAt,
            capacity: entry.capacity,
          ),
        );
      }
    }
    return out..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }
}
