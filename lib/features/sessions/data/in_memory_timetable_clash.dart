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
import 'timetable_session_plan.dart';

/// A session with the time before and after it that is taken too.
typedef _Taken = ({PlannedSession session, DateTime from, DateTime until});

/// Refuses the entry [entryId] of [timetable] when one of its sessions between [from] and [until] meets another class: by its
/// first such date, and there who gives it before the room, and the room before whoever else leads it.
Future<void> refuseTimetableClash(
  SessionTimetableRepository timetable,
  String workspaceId,
  String entryId, {
  required tz.Location Function() location,
  required Map<DateTime, DateChange> Function(String entryId) dateChanges,
  required DateTime from,
  required DateTime until,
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
  );
  final all = <_Taken>[
    for (final s in await plan.sessions(workspaceId, from: from, to: until))
      if (buffers[s.entryId] case (final before, final after))
        (session: s, from: s.startsAt.subtract(before), until: s.endsAt.add(after)),
  ];
  for (final own in all.where((t) => t.session.entryId == entryId)) {
    final others = [
      for (final t in all)
        if (t.session.entryId != entryId && t.from.isBefore(own.until) && own.from.isBefore(t.until)) t.session,
    ];
    if (others.isEmpty) continue;
    bool leads(String id) => others.any((s) => s.practitionerId == id || s.leaders.any((l) => l.practitionerId == id));
    final session = own.session;
    final helper = session.leaders.skip(1).where((l) => leads(l.practitionerId)).firstOrNull;
    final detail = leads(session.practitionerId)
        ? 'practitioner_taken'
        : session.roomId != null && others.any((s) => s.roomId == session.roomId)
        ? 'room_taken'
        : helper == null
        ? null
        : jsonEncode({'reason': 'leader_taken', 'practitioner_id': helper.practitionerId});
    if (detail == null) continue;
    throw PostgrestException(
      message: 'already taken then',
      code: DkCode.dko02,
      details: detail,
      hint: isoDay(tz.TZDateTime.from(session.startsAt, location())),
    );
  }
}
