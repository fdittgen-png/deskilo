// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two classes at one time, for a timetable held in memory: nobody leads two of them, and no room holds two (the server
// refuses it as it makes the sessions, sessions_rules and session_leaders_stand).
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/codes/dk_code.dart';
import '../domain/session_change_set.dart';
import '../domain/session_plan.dart';
import '../domain/session_timetable.dart';
import 'in_memory_given_classes.dart' show GivenDate;
import 'timetable_session_plan.dart';

/// A session with the time before and after it that is taken too.
typedef _Taken = ({PlannedSession session, DateTime from, DateTime until});

/// Refuses the entry [entryId] of [timetable] when one of its sessions in [window] meets another class: by its first such
/// date, and there who gives it before the room, and the room before whoever else leads it.
Future<void> refuseTimetableClash(
  SessionTimetableRepository timetable,
  String workspaceId,
  String entryId, {
  required tz.Location Function() location,
  required Map<DateTime, DateChange> Function(String entryId) dateChanges,
  required Map<DateTime, GivenDate?> Function(String entryId) given,
  required ({DateTime from, DateTime until}) window,
}) async {
  final buffers = {
    for (final e in await timetable.entries(workspaceId))
      e.id: (Duration(minutes: e.bufferBeforeMinutes), Duration(minutes: e.bufferAfterMinutes)),
  };
  final plan = TimetableSessionPlan(
    timetable: timetable,
    location: location,
    serviceName: (_, _) async => '',
    dateChanges: dateChanges,
    given: given,
  );
  final all = <_Taken>[
    for (final s in await plan.sessions(workspaceId, from: window.from, to: window.until))
      if (buffers[s.entryId] case (final before, final after))
        (session: s, from: s.startsAt.subtract(before), until: s.endsAt.add(after)),
  ];
  for (final own in all.where((t) => t.session.entryId == entryId)) {
    final others = [
      for (final t in all)
        if (t.session.entryId != entryId && t.from.isBefore(own.until) && own.from.isBefore(t.until)) t.session,
    ];
    if (others.isEmpty) continue;
    final session = own.session, detail = _whatIsTaken(session, others);
    if (detail == null) continue;
    throw PostgrestException(
      message: 'already taken then',
      code: DkCode.dko02,
      details: detail,
      hint: isoDay(tz.TZDateTime.from(session.startsAt, location())),
    );
  }
}

/// What of [session] one of the classes at its time, [others], has already, as the server says it; null when nothing.
String? _whatIsTaken(PlannedSession session, List<PlannedSession> others) {
  bool leads(String id) => others.any((s) => s.practitionerId == id || s.leaders.any((l) => l.practitionerId == id));
  if (leads(session.practitionerId)) return 'practitioner_taken';
  if (session.roomId != null && others.any((s) => s.roomId == session.roomId)) return 'room_taken';
  final helper = session.leaders.skip(1).where((l) => leads(l.practitionerId)).firstOrNull;
  return helper == null ? null : jsonEncode({'reason': 'leader_taken', 'practitioner_id': helper.practitionerId});
}
