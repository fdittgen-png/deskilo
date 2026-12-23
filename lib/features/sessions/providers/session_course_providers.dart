// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where courses are read, booked whole and given up, and what is read again after one was. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../application/session_course_commands.dart';
import '../data/supabase_session_courses.dart';
import '../domain/session_courses.dart';
import 'class_price_providers.dart' show classPricesProvider;
import 'my_sessions_providers.dart' show mySessionsComposerProvider;
import 'open_places_providers.dart' show openPlacesProvider;
import 'session_booking_providers.dart'
    show memberSessionBookingsProvider, upcomingSessionsProvider;
import 'session_roster_providers.dart' show sessionRosterProvider;

export '../domain/session_courses.dart';

/// Where courses are read, booked and given up.
final sessionCoursePortProvider = Provider<SessionCoursePort>(
  (ref) => SupabaseSessionCourses(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands about courses: one per port, so a lost answer is recovered with the same request id.
final sessionCourseCommandsProvider = Provider<SessionCourseCommands>(
  (ref) => SessionCourseCommands(ref.watch(sessionCoursePortProvider)),
);

/// Whose courses are read: a business and a member of it; null for the caller.
typedef SessionCoursesKey = ({String workspaceId, String? memberId});

/// The courses of a business as one person may book them, with the place they have.
final sessionCoursesProvider = FutureProvider.autoDispose
    .family<List<SessionCourse>, SessionCoursesKey>(
      (ref, key) => ref
          .watch(sessionCoursePortProvider)
          .courses(key.workspaceId, memberId: key.memberId),
    );

/// Reads again, through [invalidate], what a course booked, given up or settled in [workspaceId] changes: the courses, the
/// classes and their places, the person's bookings, what their passes cover, the rosters and the open places.
void refreshCourses(
  void Function(ProviderOrFamily provider) invalidate,
  String workspaceId,
) => <ProviderOrFamily>[
  sessionCoursesProvider,
  upcomingSessionsProvider(workspaceId),
  memberSessionBookingsProvider,
  mySessionsComposerProvider,
  classPricesProvider(workspaceId),
  sessionRosterProvider,
  openPlacesProvider,
].forEach(invalidate);
