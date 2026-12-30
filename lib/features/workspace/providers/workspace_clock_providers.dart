// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date of the test businesses of a person. A real business is never asked about: it has real time.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/business_date_gate.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/time/business_day.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/supabase_workspace_clock_repository.dart';
import '../domain/workspace.dart';
import '../domain/workspace_clock.dart';
import 'workspace_providers.dart';

/// Reads and changes the date on the server of the selected business.
final workspaceClockRepositoryProvider = Provider<WorkspaceClockRepository>(
  (ref) => SupabaseWorkspaceClockRepository(ref.watch(selectedWorkspaceClientProvider)),
  name: 'workspaceClockRepositoryProvider',
);

/// The clock of a test business with the instant this device heard it; null for a real business, for one this person does not
/// belong to, and on a server older than the chosen date. Read again when the row of the clock changes, and after a pause.
final workspaceClockProvider = FutureProvider.family<({WorkspaceClock clock, DateTime heard})?, String>((ref, workspaceId) async {
  final test = await ref.watch(
    myWorkspacesProvider.selectAsync((all) => all.any((w) => w.id == workspaceId && w.isDevelopment)),
  );
  if (!test) return null;
  final real = ref.read(realClockProvider);
  try {
    final clock = await ref.watch(workspaceClockRepositoryProvider).read(workspaceId);
    return (clock: clock, heard: real.now());
  } on Object catch (error, st) {
    if (serverErrorCode(error) != PgCode.pgrstFunctionNotFound) rethrow;
    TraceLogger.instance.log(TraceLevel.info, 'workspace', 'the server is older than the chosen date', error: error, stackTrace: st);
    return null;
  }
}, name: 'workspaceClockProvider');

/// The days, jobs and changes of a chosen date, read again after each change.
final clockHistoryProvider = FutureProvider.autoDispose.family<ClockHistory, String>((ref, workspaceId) async {
  final server = ref.watch(workspaceClockRepositoryProvider);
  await ref.watch(workspaceClockProvider(workspaceId).future);
  if (!ref.mounted) return const ClockHistory();
  // The clock is known here, the header that follows it perhaps not yet: reading it brings it up to date before the call leaves.
  ref.read(clockHeaderProvider);
  return server.history(workspaceId);
}, name: 'clockHistoryProvider');

/// The moment a [clock] heard at [heard] stands on, for the clock of the app; null: real time. While days wait the date does not run.
BusinessMoment? businessMomentOf(WorkspaceClock clock, DateTime heard) {
  if (!clock.dated) return null;
  if (!clock.runs || clock.daysLeft > 0) return BusinessMoment(stood: clock.now, heard: heard, zone: clock.timezone);
  return BusinessMoment(stood: clock.now, heard: heard, zone: clock.timezone, until: switch (businessTodayAt(clock.now, clock.timezone)) {
    KnownBusinessDay(:final nextBoundary) => nextBoundary.subtract(const Duration(milliseconds: 1)),
    _ => clock.now, // no known zone, no known midnight: it stands
  });
}

/// Puts the date in view on every call to the server of the selected business, once that business ever had one; the server refuses
/// a call made with an older date. While the date of a test business is not known, a call that may write waits for it. It goes on the calls of the database alone: the functions of the server read no such header.
final clockHeaderProvider = Provider<void>((ref) {
  final (id, test) = ref.watch(currentWorkspaceProvider.select((w) => (w.value?.id, w.value?.isDevelopment ?? false)));
  if (id == null || !test) return;
  final (known, unread, revision) = ref.watch(
    workspaceClockProvider(id).select((c) => (c.hasValue, c.hasError, c.value?.clock.revision ?? 0)),
  );
  if (known) {
    businessDateGate.known(id, revision);
  } else {
    unread ? businessDateGate.unreadable(id) : businessDateGate.ask(id);
  }
  if (known && revision == 0) return;
  final headers = ref.watch(selectedWorkspaceClientProvider).rest.headers;
  headers[clockHeader] = known ? '$id:$revision' : BusinessDateGate.unknownHeader(id);
  ref.onDispose(() => headers.remove(clockHeader));
}, name: 'clockHeaderProvider');

/// The change of the date this device made itself or has read about, per business: the banner asks for a second look only after
/// another one.
class SeenClockRevision extends Notifier<int?> {
  @override
  int? build() => null;

  /// Notes that the person knows of the date with this [revision].
  void saw(int revision) => state = revision;
}

/// The last change of the date of a business the person knows of.
final seenClockRevisionProvider = NotifierProvider.family<SeenClockRevision, int?, String>((_) => SeenClockRevision());
