// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 — the active workspace's rules: its open days, working day and where it came from, closures, the booking granularity and policies, and how a new member starts.
// Re-exported by workspace_providers.dart, which every reader imports.

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/work_hours.dart';
import '../../../core/time/workspace_calendar.dart';
import '../domain/booking_granularity.dart';
import '../domain/booking_policies.dart';
import '../domain/closure_day.dart';
import '../domain/new_member_defaults.dart';
import '../domain/work_hours_provenance.dart';
import '../domain/workspace_feature.dart';
import 'operation_context_providers.dart';
import 'workspace_core_providers.dart';

part 'workspace_rules_providers.g.dart';

/// #2561 L4: open days, hours and closures are the context's calendar; an
/// edit invalidates [workspaceContextProvider].
@riverpod
Future<List<int>> openWeekdays(Ref ref) async =>
    (await ref.watch(workspaceContextProvider.future))?.calendar.openWeekdays ??
    const [1, 2, 3, 4, 5];

/// Booking-granularity rule of the active workspace (#200); flexible
/// while no workspace is selected or the key is absent.
// The session-lived default-period controller watches this policy.
@Riverpod(keepAlive: true)
Future<BookingGranularity> bookingGranularity(Ref ref) async {
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return BookingGranularity.flexible;
  return ref
      .watch(workspaceRepositoryProvider)
      .fetchBookingGranularity(workspaceId);
}

/// The #600 booking-policy switches of the active workspace; all OFF
/// while no workspace is selected or the keys are absent.
@riverpod
Future<BookingPolicies> bookingPolicies(Ref ref) async {
  final repository = ref.watch(workspaceRepositoryProvider);
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return const BookingPolicies();
  return repository.fetchBookingPolicies(workspaceId);
}

/// #1294 — how a newly joining member starts, as the active workspace
/// says. While nothing is configured, what the server applies: the full
/// plan where places are booked, no plan where they are not.
@riverpod
Future<NewMemberDefaults> newMemberDefaults(Ref ref) async {
  // all are watched before the first wait
  final repository = ref.watch(workspaceRepositoryProvider);
  final enabled = ref.watch(enabledFeaturesProvider.future);
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return const NewMemberDefaults();
  final placesOn = (await enabled).contains(WorkspaceFeature.placeBooking);
  final stored = await repository.fetchNewMemberDefaults(workspaceId);
  return stored.forPlaces(placesOn: placesOn);
}

/// Working day of the active workspace (#446); [WorkHours.defaults]
/// while no workspace is selected or the keys are absent.
@riverpod
Future<WorkHours> workHours(Ref ref) async =>
    (await ref.watch(workspaceContextProvider.future))?.calendar.workHours ??
    WorkHours.defaults;

/// #1307 S4 — where the active workspace's working day came from. Watches
/// [workHoursProvider], so an edit or a reset re-asks.
@riverpod
Future<WorkHoursProvenance> workHoursProvenance(Ref ref) async {
  final repository = ref.watch(workspaceRepositoryProvider);
  // its failure is said where it is awaited, not while the hours still are
  final business = currentWorkspaceId(ref)..ignore();
  await ref.watch(workHoursProvider.future);
  final workspaceId = await business;
  if (workspaceId == null) return WorkHoursProvenance.productDefault;
  return repository.fetchWorkHoursProvenance(workspaceId);
}

/// One-off closure days of the active workspace, ordered by day (#127).
@riverpod
Future<List<ClosureDay>> closureDays(Ref ref) async {
  final context = await ref.watch(workspaceContextProvider.future);
  return [
    for (final c in context?.calendar.closures ?? const <CalendarClosure>[])
      ClosureDay(id: c.id, workspaceId: context!.target.workspaceId,
          day: c.day, reason: c.reason, system: c.system,
          // #5119 — an imported day keeps where it came from.
          source: c.source, sourceYear: c.sourceYear,
          sourceRegion: c.sourceRegion, refreshedAt: c.refreshedAt),
  ];
}
