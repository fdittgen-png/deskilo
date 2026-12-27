// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The absences: where they are read and written, what a page shows of them, and the sessions left without a teacher.
// While the feature is off nothing is asked of the server.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/time/clock.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../../workspace/providers/workspace_providers.dart'
    show enabledFeaturesSyncProvider, myMemberProvider, myPermissionsProvider;
import '../data/in_memory_absence_sessions.dart';
import '../data/in_memory_member_absences.dart';
import '../data/in_memory_session_roster.dart';
import '../data/supabase_member_absences.dart';
import '../domain/member_absences.dart';
import 'recorded_session_providers.dart' show shownWithClients;
import 'session_roster_providers.dart' show sessionRosterPortProvider;

// what the Demo needs to answer for absences, the date called off and the request for a substitute that follow from one
export '../data/in_memory_member_absences.dart' show InMemoryMemberAbsences, KeptAbsence;
export '../domain/member_absences.dart';
export '../domain/session_change_set.dart' show DateCancelled;
export '../domain/session_resources.dart' show WeeklyHours;
export '../domain/session_substitute.dart';
export 'session_roster_providers.dart' show sessionSubstitutePortProvider;

/// Where absences are read and written: the server, or in memory beside the Demo's rosters.
final memberAbsencePortProvider = Provider<MemberAbsencePort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => _besideRoster(ref, roster),
    _ => SupabaseMemberAbsences(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// The Demo's absences: the reader and their rights are looked up when something is asked, so they are always today's.
InMemoryMemberAbsences _besideRoster(Ref ref, InMemorySessionRoster roster) {
  String me() => ref.read(myMemberProvider).settled?.id ?? '';
  bool holds(WorkspacePermission p) => ref.read(myPermissionsProvider).contains(p);
  String? practitionerOf(String memberId) => memberId == me() ? roster.practitionerId : null;
  return InMemoryMemberAbsences(
    now: roster.now,
    reader: () => (
      memberId: me(),
      manages: holds(WorkspacePermission.manageMembers),
      plans: holds(WorkspacePermission.manageServices),
      decides: holds(WorkspacePermission.manageMembers),
    ),
    practitionerOf: practitionerOf,
    sessionsOf: (memberId, from, to) => rosterSessionsTouched(
      roster,
      practitionerOf(memberId),
      from: from,
      to: to,
      people: holds(WorkspacePermission.manageServices),
    ),
  );
}

/// Whether the business keeps absences at all.
final absencesOnProvider = Provider<bool>(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.memberAbsences),
);

/// Whether the reader plans the classes, so the acts on a session without its teacher are theirs.
final plansSessionsProvider = Provider<bool>(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageServices),
);

/// Business days, both included, whose absences a page shows.
typedef AbsenceDays = ({String workspaceId, DateTime from, DateTime to});

/// How far back and ahead a page looks that is not about one week.
const int _daysBack = 31;
const int _daysAhead = 366;

/// The days around today that the pages without a week of their own look at.
final absenceDaysAroundProvider = Provider.autoDispose.family<AbsenceDays, String>((ref, workspaceId) {
  final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
  return (
    workspaceId: workspaceId,
    from: addCalendarDays(today, -_daysBack),
    to: addCalendarDays(today, _daysAhead),
  );
});

/// The absences the reader may know on those days, by start, without any reason.
final absencesProvider = FutureProvider.autoDispose.family<List<MemberAbsence>, AbsenceDays>((ref, days) async {
  if (!ref.watch(absencesOnProvider)) return const [];
  return shownWithClients(
    ref,
    ref.watch(memberAbsencePortProvider).absences(days.workspaceId, from: days.from, to: days.to),
    (absences) => [for (final a in absences) a.named(recordingName(a.memberId, a.person))],
  );
}, name: 'absencesProvider');

/// One absence of a business.
typedef _AbsenceKey = ({String workspaceId, String absenceId});

/// The sessions one absence touches; none, and nothing asked, where the business has no sessions.
final absenceSessionsProvider = FutureProvider.autoDispose.family<List<TouchedSession>, _AbsenceKey>((ref, key) async {
  if (!ref.watch(absencesOnProvider)) return const [];
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions)) return const [];
  return shownWithClients(
    ref,
    ref.watch(memberAbsencePortProvider).sessions(key.workspaceId, absenceId: key.absenceId),
    (sessions) => [
      for (final s in sessions)
        s.withPeople([
          for (final p in s.people ?? const <TouchedPlace>[]) // empty-ok: a reader without the people sees none
            (bookingId: p.bookingId, memberId: p.memberId, person: recordingName(p.memberId, p.person)),
        ]),
    ],
  );
}, name: 'absenceSessionsProvider');

/// The reason of one absence, null for a word this build does not know. Watched by the page of that absence alone, once somebody opened it.
final absenceKindProvider = FutureProvider.autoDispose.family<AbsenceKind?, _AbsenceKey>(
  (ref, key) => ref.watch(memberAbsencePortProvider).kind(key.workspaceId, absenceId: key.absenceId),
  // a reader who does not decide is refused: asking again changes nothing
  retry: (_, _) => null,
  name: 'absenceKindProvider',
);

/// A session without a teacher, with the absence that left it so.
typedef OpenSession = ({MemberAbsence absence, TouchedSession session});

/// The sessions to come that nobody is left to teach because of an absence, by start, each once. For whoever plans.
/// Held until what each absence touches is asked for.
final sessionsWithoutTeacherProvider = FutureProvider.autoDispose.family<List<OpenSession>, String>((ref, workspaceId) => readToEnd(ref, () async {
  if (!ref.watch(absencesOnProvider) || !ref.watch(plansSessionsProvider)) return const [];
  final now = ref.watch(clockProvider).now();
  final absences = await ref.watch(absencesProvider(ref.watch(absenceDaysAroundProvider(workspaceId))).future);
  final away = [
    for (final a in absences)
      if (a.takesTime && !a.overAt(now)) a,
  ];
  final touched = await Future.wait([
    for (final a in away) ref.watch(absenceSessionsProvider((workspaceId: workspaceId, absenceId: a.id)).future),
  ]);
  final open = <String, OpenSession>{};
  for (final (at, sessions) in touched.indexed) {
    for (final s in sessions) {
      // more days that are only asked for take nothing yet
      if (s.withoutTeacher && away[at].meets(s.startsAt, s.endsAt)) {
        open.putIfAbsent(s.sessionId, () => (absence: away[at], session: s));
      }
    }
  }
  return open.values.toList()..sort((a, b) => a.session.startsAt.compareTo(b.session.startsAt));
}), name: 'sessionsWithoutTeacherProvider');

/// Reads every absence and what each touches again, after a change.
void readAbsencesAgain(WidgetRef ref) {
  ref
    ..invalidate(absencesProvider)
    ..invalidate(absenceSessionsProvider);
}
