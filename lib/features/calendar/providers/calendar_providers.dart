// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/calendar/calendar_item.dart';
import '../../../core/trace/traced.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_calendar_repository.dart';
import '../domain/calendar_repository.dart';

part 'calendar_providers.g.dart';

@Riverpod(keepAlive: true)
CalendarRepository calendarRepository(Ref ref) =>
    SupabaseCalendarRepository(ref.watch(selectedWorkspaceClientProvider));

/// One range of the hub (#718), cached per [query] — a re-tap of the
/// same day costs nothing, a different day is a different key. Realtime
/// invalidates the whole family when any dated table changes, so a
/// booking made on another device lands in the open range too.
@riverpod
Future<CalendarPage> calendarItems(Ref ref, CalendarQuery query) async {
  final repository = ref.watch(calendarRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return CalendarPage.empty;
  return traced(
    'calendar',
    'calendar items',
    () => repository.fetchItems(workspaceId, query),
    source: calendarItemsProvider.name,
  );
}

/// Who could look at my data (#719).
@riverpod
Future<AccessMap> whoCanAccessMe(Ref ref) async {
  final repository = ref.watch(calendarRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return AccessMap.empty;
  return traced(
    'privacy',
    'who can access me',
    () => repository.whoCanAccessMe(workspaceId),
    source: whoCanAccessMeProvider.name,
  );
}

/// Who DID look (#719): rows about me, or the workspace's for a member
/// who manages members — the server decides which.
@riverpod
Future<List<DataAccessEntry>> dataAccessLog(Ref ref) async {
  final repository = ref.watch(calendarRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return traced(
    'privacy',
    'access log',
    () => repository.fetchAccessLog(workspaceId),
    source: dataAccessLogProvider.name,
  );
}
