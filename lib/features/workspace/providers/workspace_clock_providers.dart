// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date of the test businesses of a person. A real business is never asked about: it has real time.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/business_date_gate.dart';
import '../../../core/backend/context_client_providers.dart' show personalClientProvider, selectedWorkspaceHostProvider;
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/business_day.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/clock_doubt.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/supabase_workspace_clock_repository.dart';
import '../domain/member.dart';
import '../domain/workspace.dart';
import '../domain/workspace_clock.dart';
import '../domain/workspace_feature.dart';
import 'workspace_providers.dart';

/// Reads and changes the date on the server of its business: a selected one on a linked server is asked there, all others on the
/// server the person is signed in to.
final workspaceClockRepositoryProvider = Provider<WorkspaceClockRepository>((ref) {
  final linked = ref.watch(selectedWorkspaceHostProvider.select((host) => host?.workspaceId));
  final selected = ref.watch(selectedWorkspaceClientProvider);
  if (linked == null) return SupabaseWorkspaceClockRepository((_) => selected);
  final home = ref.watch(personalClientProvider);
  return SupabaseWorkspaceClockRepository((id) => id == linked ? selected : home);
}, name: 'workspaceClockRepositoryProvider');

/// The clock of a test business with the instant this device heard it; null for a real business, for one this person neither
/// belongs to nor operates or waits to be let into, and on a server older than the chosen date. Read again when the row of the clock changes, after
/// a pause, and once the business lets the person in.
final workspaceClockProvider = FutureProvider.family<({WorkspaceClock clock, DateTime heard})?, String>((ref, workspaceId) async {
  final linked = ref.watch(selectedWorkspaceHostProvider.select((host) => host?.workspaceId == workspaceId));
  // whether a date may be chosen hangs on its function too: switched on or off, the clock is read again
  (bool, bool?, bool) seen(Workspace? w) =>
      (w?.id == workspaceId && w!.isDevelopment, w?.featureFlags[WorkspaceFeature.systemDate.name], w?.id == workspaceId);
  final (test, _, own) = linked // the list of the person holds the businesses of their own server only
      ? await ref.watch(currentWorkspaceProvider.selectAsync(seen))
      : await ref.watch(myWorkspacesProvider.selectAsync((all) => seen(all.where((w) => w.id == workspaceId).firstOrNull)));
  // somebody else's business: only the operator of the installation helps one whose day is stuck, and opens its page for that
  final visits = !own && !linked && await ref.watch(isPlatformOwnerProvider.future);
  if (!visits && (!test || !linked && !await _letIn(ref, workspaceId))) return null;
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

/// Whether the business [workspaceId] has let the person in, as the server asks it: until then it tells them no date, and what they
/// send, such as taking their request back, goes out without one. The open business is asked for the membership itself, which is
/// read again with it; the list of all memberships may still be the one from before joining. A membership that is not there counts
/// as not let in. Memberships that cannot be read keep nobody from the date.
Future<bool> _letIn(Ref ref, String workspaceId) async {
  bool belongs(Member? m) => m?.workspaceId == workspaceId && const {MemberStatus.active, MemberStatus.paused}.contains(m?.status);
  try {
    return ref.watch(currentWorkspaceProvider.select((w) => w.value?.id == workspaceId))
        ? await ref.watch(myMemberProvider.selectAsync(belongs))
        : await ref.watch(myMembershipsProvider.selectAsync((mine) => mine.any(belongs)));
  } on Object catch (error, st) {
    TraceLogger.instance.warn('workspace', 'whether the person waits to be let in is not known', error: error, stackTrace: st);
    return true;
  }
}

/// Whether the page of the date is open to the person in this business: only to who may choose it, in a test business alone, while
/// the feature is on; with a date in force it stays, so that the way back to real time is never shut.
final systemDateOfferedProvider = Provider.family<bool, String>((ref, workspaceId) {
  final clock = ref.watch(workspaceClockProvider(workspaceId)).settled?.clock;
  if (clock == null || !clock.mayChange) return false;
  return clock.dated || ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.systemDate);
}, name: 'systemDateOfferedProvider');

/// The test businesses of the person on the server they are signed in to; the same set until it changes.
final testBusinessIdsProvider = Provider<Set<String>>((ref) {
  final ids = ref.watch(
    myWorkspacesProvider.select((all) {
      final read = all.value ?? const <Workspace>[]; // empty-ok: no line of theirs is shown then, and the page says so
      return [for (final w in read) if (w.isDevelopment) w.id].join(' ');
    }),
  );
  return ids.isEmpty ? const {} : ids.split(' ').toSet();
}, name: 'testBusinessIdsProvider');

/// The days, jobs and changes of a chosen date, read again after each change.
final clockHistoryProvider = FutureProvider.autoDispose.family<ClockHistory, String>((ref, workspaceId) async {
  final date = ref.watch(workspaceClockProvider(workspaceId).future);
  final server = ref.watch(workspaceClockRepositoryProvider);
  await date;
  if (!ref.mounted) return const ClockHistory();
  // The clock is known here, the header that follows it perhaps not yet: reading it brings it up to date before the call leaves.
  ref.read(clockHeaderProvider);
  return server.history(workspaceId);
}, name: 'clockHistoryProvider');

/// When a record of a business was really made; null without a question to the server while the open business never had a chosen date,
/// and for a record of another one.
final madeAtProvider = FutureProvider.autoDispose.family<DateTime?, ({String business, MadeRecord record, String id})>((ref, of) async {
  if (!ref.watch(businessHadDateProvider)) return null;
  if (ref.watch(currentWorkspaceProvider.select((w) => w.value?.id)) != of.business) return null;
  return ref.watch(workspaceClockRepositoryProvider).madeAt(of.business, of.record, of.id);
}, name: 'madeAtProvider');

/// The moment a [clock] heard at [heard] stands on, for the clock of the app; null: real time. While days wait the date does not run.
BusinessMoment? businessMomentOf(WorkspaceClock clock, DateTime heard) {
  if (!clock.dated) return null;
  if (!clock.runs || clock.daysLeft > 0) return BusinessMoment(stood: clock.now, heard: heard, zone: clock.timezone);
  return BusinessMoment(stood: clock.now, heard: heard, zone: clock.timezone, until: switch (businessTodayAt(clock.now, clock.timezone)) {
    KnownBusinessDay(:final nextBoundary) => nextBoundary.subtract(const Duration(milliseconds: 1)),
    _ => clock.now, // no known zone, no known midnight: it stands
  });
}

/// Tells the place where calls leave which businesses of the person are tests, so that a write to one that is not selected, as Me
/// makes them, says the date of that one. The date is asked for when such a call is made, never before.
final _businessDatesOfCallsProvider = Provider<void>((ref) {
  final tests = ref.watch(testBusinessIdsProvider);
  void readAgain() {
    for (final id in tests) {
      if (ref.exists(workspaceClockProvider(id))) ref.invalidate(workspaceClockProvider(id));
    }
  }

  businessDateGate.know(tests, (id) async {
    final clock = workspaceClockProvider(id);
    if (ref.read(clock).hasError) ref.invalidate(clock);
    return (await ref.read(clock.future))?.clock.revision ?? 0;
  });
  clockDoubts.addListener(readAgain);
  ref.onDispose(() {
    clockDoubts.removeListener(readAgain);
    businessDateGate.know(const {}, null);
  });
}, name: 'businessDatesOfCallsProvider');

/// Puts the date in view on every call to the server of the selected business, once that business ever had one; the server refuses
/// a call made with an older date. While the date of a test business is not known, a call that may write waits for it. It goes on the calls of the database alone: the functions of the server read no such header.
final clockHeaderProvider = Provider<void>((ref) {
  ref.watch(_businessDatesOfCallsProvider);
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
