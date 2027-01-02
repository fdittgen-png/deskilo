// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where courses are read, booked whole and given up, and what is read again after one was. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/settings/setting_defaults.g.dart';
import '../../money/providers/money_providers.dart' show servicesProvider;
import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../../workspace/providers/settings_providers.dart'
    show settingsSetProvider;
import '../application/session_course_commands.dart';
import '../data/supabase_session_courses.dart';
import '../domain/session_courses.dart';
import 'class_price_providers.dart' show classPricesProvider;
import 'my_course_providers.dart' show myCoursesProvider;
import 'my_sessions_providers.dart' show mySessionsComposerProvider;
import 'open_places_providers.dart' show openPlacesProvider;
import 'session_booking_providers.dart'
    show memberSessionBookingsProvider, upcomingSessionsProvider;
import 'session_roster_providers.dart' show rosterDayProvider, sessionRosterProvider;

export '../domain/session_courses.dart';

/// Where courses are read, booked and given up.
final sessionCoursePortProvider = Provider<SessionCoursePort>(
  (ref) => SupabaseSessionCourses(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands about courses: one per port, so a lost answer is recovered with the same request id.
final sessionCourseCommandsProvider = Provider<SessionCourseCommands>(
  (ref) => SessionCourseCommands(ref.watch(sessionCoursePortProvider)),
);

/// The courses of a business as one person may book them, with the place they have; the member null for the caller.
final sessionCoursesProvider = FutureProvider.autoDispose
    .family<List<SessionCourse>, ({String workspaceId, String? memberId})>(
      (ref, key) => ref
          .watch(sessionCoursePortProvider)
          .courses(key.workspaceId, memberId: key.memberId),
      name: 'sessionCoursesProvider',
    );

/// How many hours before its first date a course of a service can be given up without owing it: the service's own rule, else
/// the business's. Null until both were read, so that no wrong time is said.
final courseCancelHoursProvider = Provider.autoDispose
    .family<int?, ({String workspaceId, String serviceId})>((ref, key) {
      final service = ref
          .watch(servicesProvider)
          .value
          ?.where((s) => s.id == key.serviceId)
          .firstOrNull;
      final rules = ref.watch(settingsSetProvider(key.workspaceId)).value;
      if (service == null || rules == null) return null;
      if (service.session.cancelHours case final own?) return own;
      final hours = rules.effective['sessions.cancel_deadline_hours'];
      return hours is num
          ? hours.toInt()
          : int.tryParse('${hours ?? ''}') ??
                SettingDefaults.sessionsCancelDeadlineHours;
    });

/// Reads again, through [invalidate], what a course booked, given up or settled in [workspaceId] changes: the courses, the
/// classes and their places, the person's bookings, what their passes cover, the rosters and the open places.
void refreshCourses(
  void Function(ProviderOrFamily provider) invalidate,
  String workspaceId,
) => <ProviderOrFamily>[
  sessionCoursesProvider,
  myCoursesProvider,
  upcomingSessionsProvider(workspaceId),
  memberSessionBookingsProvider,
  mySessionsComposerProvider,
  classPricesProvider(workspaceId),
  sessionRosterProvider,
  // the list of the day beside a roster counts the same people
  rosterDayProvider,
  openPlacesProvider,
].forEach(invalidate);
