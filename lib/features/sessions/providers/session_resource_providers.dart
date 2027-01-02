// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a business's practitioners and its timetable are read. Apart from session_providers.dart, which reaches the
// money pages through the courses: the reads of a person's own sessions need these and nothing of that.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/supabase_session_resources.dart';
import '../data/supabase_session_timetable.dart';
import '../domain/session_resources.dart';
import '../domain/session_timetable.dart';
import 'recorded_session_providers.dart' show shownWithClients;
import 'recorded_sessions.dart' show recordingPractitioner;

/// The repository of rooms and practitioners. The Demo overrides it.
final sessionResourceRepositoryProvider = Provider<SessionResourceRepository>(
  (ref) => SupabaseSessionResources(ref.watch(selectedWorkspaceClientProvider)),
);

/// The practitioners of [workspaceId], retired ones included, by name; invented people while the app is being filmed.
final sessionPractitionersProvider = FutureProvider.autoDispose.family<List<SessionPractitioner>, String>(
  (ref, workspaceId) => shownWithClients(
    ref,
    ref.watch(sessionResourceRepositoryProvider).practitioners(workspaceId),
    (all) => [for (final p in all) recordingPractitioner(p)],
  ),
  name: 'sessionPractitionersProvider',
);

/// When each practitioner of [workspaceId] who has hours works, for whoever books with them.
final practitionerTimesProvider = FutureProvider.autoDispose.family<List<PractitionerTimes>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).practitionerTimes(workspaceId),
  name: 'practitionerTimesProvider',
);

/// #3631 -- the repository of the timetable. The Demo overrides it.
final sessionTimetableRepositoryProvider = Provider<SessionTimetableRepository>(
  (ref) => SupabaseSessionTimetable(ref.watch(selectedWorkspaceClientProvider)),
);

/// How many weeks ahead [workspaceId]'s sessions are made.
final sessionWeeksAheadProvider = FutureProvider.family<int, String>(
  (ref, workspaceId) => ref.watch(sessionTimetableRepositoryProvider).weeksAhead(workspaceId),
  name: 'sessionWeeksAheadProvider',
);
