// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dates the projects and the classes put on the person's own calendar where no server answers it (the Demo), composed
// where the app is assembled: the scope hands its businesses, the app knows the project book and the timetable. They are
// the dates me_calendar_page answers from the server.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/calendar/class_role.dart';
import '../features/me/domain/me_calendar.dart';
import '../features/projects/data/project_repository.dart';
import '../features/projects/domain/project.dart';
import '../features/projects/providers/project_providers.dart';
import '../features/sessions/domain/session_plan.dart';
import '../features/sessions/providers/session_providers.dart' show sessionPlanReaderProvider;

/// How far before UTC's midnight a day starts on the clock furthest ahead.
const Duration _furthestAhead = Duration(hours: 14);

/// How far after UTC's midnight a day ends on the clock furthest behind.
const Duration _furthestBehind = Duration(hours: 36);

/// The longest a class that started before the period may still last.
const Duration _longestClass = Duration(days: 1);

/// The projects of a business, read from its project book.
MeBusinessDates meProjectsFromApp(Ref ref) => (workspaceId, business, from, to) async {
  final book = await ProjectRepository(ref.read(projectCommandProvider)).book(workspaceId);
  return meProjectItems(book, workspaceId, business, from, to);
};

/// The classes a member teaches in a business, read from its timetable; [practitionerOf] says which practitioner of the
/// business the member is, null for none.
MeMemberDates meClassesFromApp(Ref ref, String? Function(String workspaceId, String memberId) practitionerOf) => (workspaceId, business, memberId, from, to) async {
  final me = practitionerOf(workspaceId, memberId);
  if (me == null) return const [];
  final plan = ref.read(sessionPlanReaderProvider);
  return [
    for (final s in await plan.sessions(workspaceId, from: from.subtract(_longestClass), to: to))
      if (s.practitionerId == me && s.state != PlannedSessionState.cancelled)
        if (s.endsAt.isAfter(from) && s.startsAt.isBefore(to))
          MeCalendarItem(
            kind: MeCalendarKind.teaching,
            id: s.id,
            businessId: workspaceId,
            business: business,
            member: true,
            at: s.startsAt,
            until: s.endsAt,
            title: s.serviceName,
            state: s.state.name,
            role: ClassRole.teacher,
            key: '${MeCalendarKind.teaching.wire}:${s.id}',
          ),
  ];
};

/// The dates of [book] in the business [businessId] named [business] that touch [from]..[to], as me_calendar_page answers
/// them: the work at its hour or for its day, each project's first day, and its last when it has one. The title alone.
@visibleForTesting
List<MeCalendarItem> meProjectItems(ProjectBook book, String businessId, String business, DateTime from, DateTime to) {
  MeCalendarItem item(String project, String title, MeProjectDate date, String key, {DateTime? day, DateTime? at, DateTime? until}) =>
      MeCalendarItem(
        kind: MeCalendarKind.project,
        id: project,
        businessId: businessId,
        business: business,
        member: true,
        at: at ?? day!,
        until: until,
        day: day,
        title: title,
        state: date.wire,
        key: '${MeCalendarKind.project.wire}:$key',
      );
  // a day is answered a little around the period, as the server does: the reader keeps the days of theirs
  bool near(DateTime day) =>
      day.subtract(_furthestAhead).isBefore(to) && day.add(_furthestBehind).isAfter(from);
  return [
    for (final e in book.entries)
      if (e.atTime case final at?) ...[
        if (at.add(Duration(minutes: e.minutes)) case final until when at.isBefore(to) && until.isAfter(from))
          item(e.project, e.label, MeProjectDate.entry, e.id, at: at, until: until),
      ] else if (DateTime.parse(e.day) case final day when near(day))
        item(e.project, e.label, MeProjectDate.entry, e.id, day: day),
    for (final p in book.projects) ...[
      if (DateTime.parse(p.starts) case final day when near(day)) item(p.id, p.title, MeProjectDate.first, '${p.id}:first', day: day),
      if (p.ends case final ends?)
        if (DateTime.parse(ends) case final day when near(day)) item(p.id, p.title, MeProjectDate.last, '${p.id}:last', day: day),
    ],
  ];
}
